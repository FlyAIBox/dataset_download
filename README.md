# dataset download

本目录包含针对 `AI4S_数据集列表_V0.82_0701.xlsx` 工作表 `数据集` 中 56 条数据集记录的可断点续传、并发下载工具。

## 文件说明

| 文件 | 说明 |
|------|------|
| `ai4s_datasets_manifest.csv` | 从 Excel 工作簿生成的数据集清单 |
| `download_datasets.py` | 主调度器与各平台（ModelScope / Hugging Face / GitHub）下载逻辑 |
| `setup_dataset_downloader.sh` | 创建本地 `.venv` 并安装 Python 依赖 |
| `run_dataset_download.sh` | 前台入口脚本，适合配合 `nohup` 后台运行 |
| `download_config.example.env` | 凭据配置模板；仅在需要时复制为 `download_config.env` |

## 依赖检查

```bash
cd "/work/home/yiziqinx/ai4s/dataset_download"
bash setup_dataset_downloader.sh
./run_dataset_download.sh --check-deps
```

安装脚本仅向 `./.venv` 写入依赖，不使用 `sudo`，也不会修改系统 Python。若本机缺少 Python 3.8+，会在 `./.runtime/miniforge3` 下引导安装 Miniforge，再用该本地 Python 创建 `./.venv`。设置 `BOOTSTRAP_PYTHON=0` 可禁用此行为。

安装脚本支持以下环境变量：

| 环境变量 | 默认值 | 含义 |
|----------|--------|------|
| `PYTHON_BIN` | 自动查找 | 指定用于创建 `.venv` 的 Python 3.8+ 解释器 |
| `PIP_INDEX_URL` | pip 默认源 | 指定 pip 镜像源 |
| `PIP_TIMEOUT` | `60` | pip 单次网络超时时间（秒） |
| `PIP_RETRIES` | `2` | pip 网络重试次数 |
| `UPGRADE_PIP` | `0` | 是否在安装依赖前升级 pip |

### 已验证的服务器环境流程

`login10` 上 `python/3.8.10` 模块缺少运行库，建议使用 `anaconda3/2023.09` 创建 `.venv`：

```bash
cd "/work/home/yiziqinx/ai4s/dataset_download"

module purge
module load anaconda3/2023.09

PYTHON_BIN="$(command -v python3 2>/dev/null || command -v python)"
"$PYTHON_BIN" --version

PYTHON_BIN="$PYTHON_BIN" \
BOOTSTRAP_PYTHON=0 \
PIP_INDEX_URL=https://pypi.tuna.tsinghua.edu.cn/simple \
bash setup_dataset_downloader.sh
```

创建好 `.venv` 后，后续运行可直接使用项目内 Python，不再依赖 module：

```bash
cd "/work/home/yiziqinx/ai4s/dataset_download"
PYTHON_BIN="$PWD/.venv/bin/python" DEST_DIR=/work/home/yiziqinx/ai4s/dataset ./run_dataset_download.sh --check-deps
```

## 凭据配置

大多数公开数据集无需凭据。对于私有、需授权或 gated 数据集，将 `download_config.example.env` 复制为 `download_config.env` 并编辑。

请使用 Token，而非明文密码：

```bash
HF_TOKEN=hf_xxx
MODELSCOPE_TOKEN=xxx
```

配置文件中保留了用户名/密码占位符，但下载器不会自动提交明文密码。

### Hugging Face 网络不可达处理

若单数据集日志出现：

```text
ConnectError: [Errno 101] Network is unreachable
LocalEntryNotFoundError: ... please check your internet connection and try again
```

这通常表示当前运行节点无法直接访问 Hugging Face，而不是目标数据集不存在。先在同一节点检查到 `huggingface.co:443` 的连通性：

```bash
python - <<'PY'
import socket
socket.create_connection(("huggingface.co", 443), timeout=10).close()
print("ok")
PY
```

下载器默认使用 Hugging Face 镜像：

```bash
HF_ENDPOINT=https://hf-mirror.com
```

也可以在启动命令中显式指定：

```bash
HF_ENDPOINT=https://hf-mirror.com \
PYTHON_BIN="$PWD/.venv/bin/python" \
DEST_DIR=/work/home/yiziqinx/ai4s/dataset \
CONCURRENCY=2 \
PER_REPO_WORKERS=8 \
RESERVE_SPACE=100G \
nohup bash ./run_dataset_download.sh > nohup_dataset_download_$(date +%Y%m%d_%H%M%S).log 2>&1 &
```

若仍不可达，请额外在 `download_config.env` 中配置单位提供的代理：

```bash
HTTPS_PROXY=http://<proxy-host>:<proxy-port>
HTTP_PROXY=http://<proxy-host>:<proxy-port>
```

下载器会自动读取 `download_config.env` 并传给子进程。临时网络错误会在单个仓库内默认重试 2 次，退避间隔为 60 秒、120 秒；可用 `DOWNLOAD_RETRIES=0` 关闭，或调整 `DOWNLOAD_RETRIES` / `RETRY_BACKOFF`。

## 试运行（Dry Run）

不实际下载，仅列出待下载任务并显示当前状态：

```bash
DEST_DIR=/work/home/yiziqinx/ai4s/dataset ./run_dataset_download.sh --dry-run
```

## 单条真实下载测试

正式全量下载前，可先选一个小数据集验证链路。下面命令只测试 `dataset-055`，不会触发全量 56 条任务：

```bash
cd "/work/home/yiziqinx/ai4s/dataset_download"

awk -F, 'NR==1 || $1=="dataset-055"' ai4s_datasets_manifest.csv > test_manifest_dataset_055.csv

./.venv/bin/python download_datasets.py \
  --manifest test_manifest_dataset_055.csv \
  --dest-dir /work/home/yiziqinx/ai4s/dataset \
  --state-dir /work/home/yiziqinx/ai4s/dataset_download/test_state_dataset_055 \
  --concurrency 1 \
  --per-repo-workers 2 \
  --reserve-space 1G \
  --force \
  --dry-run

./.venv/bin/python download_datasets.py \
  --manifest test_manifest_dataset_055.csv \
  --dest-dir /work/home/yiziqinx/ai4s/dataset \
  --state-dir /work/home/yiziqinx/ai4s/dataset_download/test_state_dataset_055 \
  --concurrency 1 \
  --per-repo-workers 2 \
  --reserve-space 1G \
  --force \
  --progress-interval 5
```

测试成功时，目标目录应出现：

```text
/work/home/yiziqinx/ai4s/dataset/modelscope/dataset/ai4s_Tropical-Cyclone-Satellite-Analysis/
```

## 后台运行

```bash
cd "/work/home/yiziqinx/ai4s/dataset_download"
HF_ENDPOINT=https://hf-mirror.com \
PYTHON_BIN="$PWD/.venv/bin/python" \
DEST_DIR=/work/home/yiziqinx/ai4s/dataset \
CONCURRENCY=2 \
PER_REPO_WORKERS=8 \
RESERVE_SPACE=100G \
nohup bash ./run_dataset_download.sh > nohup_dataset_download_$(date +%Y%m%d_%H%M%S).log 2>&1 &
```

### 默认参数

| 环境变量 | 默认值 | 含义 |
|----------|--------|------|
| `CONCURRENCY` | `2` | 同时下载的数据集仓库数量 |
| `PER_REPO_WORKERS` | `8` | 每个 Hugging Face 数据集仓库内部的并行 worker 数 |
| `HF_ENDPOINT` | `https://hf-mirror.com` | Hugging Face 下载 endpoint，可通过环境变量或 `download_config.env` 覆盖 |
| `DOWNLOAD_RETRIES` | `2` | 单个仓库遇到临时网络错误时的额外重试次数 |
| `RETRY_BACKOFF` | `60` | 单个仓库重试的指数退避基准秒数 |
| `RESERVE_SPACE` | `100G` | 磁盘剩余空间低于此阈值时，停止启动新任务并终止进行中的下载 |

## 进度查看与断点续传

下载进行中时，请勿使用 `run_dataset_download.sh --status`，该命令会刷新状态。应直接查询进程列表和 SQLite 数据库。

检查调度器是否仍在运行：

```bash
ps -u "$USER" -o pid,ppid,stat,etime,pcpu,pmem,cmd | grep -E 'run_dataset_download|download_datasets.py' | grep -v grep
```

从状态数据库查询实时计数：

```bash
cd "/work/home/yiziqinx/ai4s/dataset_download"
./.venv/bin/python - <<'PY'
import sqlite3
p='/work/home/yiziqinx/ai4s/dataset/_download_state/downloads.sqlite3'
con=sqlite3.connect(p)
for status, count in con.execute("select status, count(*) from downloads group by status"):
    print(status, count)
PY
```

跟踪主日志：

```bash
cd "/work/home/yiziqinx/ai4s/dataset_download"
tail -f nohup_dataset_download_*.log
```

跟踪单个数据集日志：

```bash
tail -f /work/home/yiziqinx/ai4s/dataset/_download_state/logs/dataset-001.log
```

下载全部结束后，也可使用：

```bash
cd "/work/home/yiziqinx/ai4s/dataset_download"
DEST_DIR=/work/home/yiziqinx/ai4s/dataset ./run_dataset_download.sh --status
```

### 状态与日志目录

状态与日志写入：

```text
/work/home/yiziqinx/ai4s/dataset/_download_state/
```

重要文件：

| 文件 | 说明 |
|------|------|
| `downloads.sqlite3` | 持久化状态数据库 |
| `status_summary.json` | 总数 / 成功 / 失败 / 运行中 / 待处理统计 |
| `failed_downloads.csv` | 失败数据集的 ID、URL、错误信息与日志路径 |
| `logs/*.log` | 每个数据集独立的下载日志 |

### 续传与重试

重复执行相同命令会从状态数据库断点续传：

- 已成功的行会被跳过
- 失败和中断的行默认会重试
- 添加 `--no-retry-failed`：保留失败记录但不重试
- 添加 `--force`：将所有行重置为待处理（pending）

## 下载实现说明

- Hugging Face 数据集使用 `huggingface_hub.snapshot_download(..., repo_type="dataset")`。
- ModelScope 数据集优先尝试 Python SDK；如 SDK 参数不兼容，会回退到 `modelscope download --dataset ... --local_dir ...`。
- GitHub 条目使用 `git clone --recursive`，若系统存在 `git-lfs` 会额外执行 `git lfs pull`。

参考文档：

- https://huggingface.co/docs/huggingface_hub/en/guides/download
- https://modelscope.cn/docs/datasets/download

## 服务器磁盘空间检查

运行前请确认配额与目标文件系统：

```bash
pwd
quota -s
df -h /work/home/yiziqinx
df -h /work
```

下载器会检查 `DEST_DIR` 所在文件系统的剩余空间，因此请将 `DEST_DIR` 设置在数据集文件实际存放的文件系统上。
