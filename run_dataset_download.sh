#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHON_BIN="${PYTHON_BIN:-$HERE/.venv/bin/python}"
if [ ! -x "$PYTHON_BIN" ]; then
  if [ "${PYTHON_FALLBACK:-}" != "" ]; then
    PYTHON_BIN="$PYTHON_FALLBACK"
  elif command -v python3 >/dev/null 2>&1; then
    PYTHON_BIN="$(command -v python3)"
  elif command -v python >/dev/null 2>&1; then
    PYTHON_BIN="$(command -v python)"
  else
    PYTHON_BIN="python3"
  fi
fi

if ! "$PYTHON_BIN" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 8) else 1)' >/dev/null 2>&1; then
  echo "Python >= 3.8 required. Run setup_dataset_downloader.sh or set PYTHON_BIN to a Python 3.8+ interpreter." >&2
  exit 2
fi

DEST_DIR="${DEST_DIR:-/work/home/yiziqinx/ai4s/dataset}"
STATE_DIR="${STATE_DIR:-$DEST_DIR/_download_state}"
CONFIG_FILE="${CONFIG_FILE:-$HERE/download_config.env}"
CONCURRENCY="${CONCURRENCY:-2}"
PER_REPO_WORKERS="${PER_REPO_WORKERS:-8}"
DOWNLOAD_RETRIES="${DOWNLOAD_RETRIES:-2}"
RETRY_BACKOFF="${RETRY_BACKOFF:-60}"
RESERVE_SPACE="${RESERVE_SPACE:-100G}"
PROGRESS_INTERVAL="${PROGRESS_INTERVAL:-30}"

exec "$PYTHON_BIN" "$HERE/download_datasets.py" \
  --manifest "$HERE/ai4s_datasets_manifest.csv" \
  --dest-dir "$DEST_DIR" \
  --state-dir "$STATE_DIR" \
  --config "$CONFIG_FILE" \
  --concurrency "$CONCURRENCY" \
  --per-repo-workers "$PER_REPO_WORKERS" \
  --download-retries "$DOWNLOAD_RETRIES" \
  --retry-backoff "$RETRY_BACKOFF" \
  --reserve-space "$RESERVE_SPACE" \
  --progress-interval "$PROGRESS_INTERVAL" \
  "$@"
