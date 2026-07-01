#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VENV_DIR="${VENV_DIR:-$HERE/.venv}"
RUNTIME_DIR="${RUNTIME_DIR:-$HERE/.runtime}"
BOOTSTRAP_PYTHON="${BOOTSTRAP_PYTHON:-1}"
MINIFORGE_URL="${MINIFORGE_URL:-https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-Linux-x86_64.sh}"
PIP_TIMEOUT="${PIP_TIMEOUT:-60}"
PIP_RETRIES="${PIP_RETRIES:-2}"
UPGRADE_PIP="${UPGRADE_PIP:-0}"

python_ok() {
  command -v "$1" >/dev/null 2>&1 || return 1
  "$1" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 8) else 1)' >/dev/null 2>&1
}

pick_python() {
  if [ "${PYTHON_BIN:-}" != "" ] && python_ok "$PYTHON_BIN"; then
    echo "$PYTHON_BIN"
    return 0
  fi
  for candidate in python3 python; do
    if python_ok "$candidate"; then
      command -v "$candidate"
      return 0
    fi
  done
  return 1
}

bootstrap_python() {
  mkdir -p "$RUNTIME_DIR"
  local installer="$RUNTIME_DIR/miniforge.sh"
  local prefix="$RUNTIME_DIR/miniforge3"
  if [ ! -x "$prefix/bin/python" ]; then
    echo "Python >= 3.8 not found. Bootstrapping Miniforge under $prefix" >&2
    if [ -e "$prefix" ]; then
      local stale_prefix="${prefix}.incomplete.$(date +%Y%m%d_%H%M%S)"
      echo "Found incomplete Miniforge prefix at $prefix; moving it to $stale_prefix" >&2
      mv "$prefix" "$stale_prefix"
    fi
    rm -f "$installer"
    if command -v curl >/dev/null 2>&1; then
      if ! curl -fL "$MINIFORGE_URL" -o "$installer"; then
        echo "Failed to download Miniforge from $MINIFORGE_URL" >&2
        exit 2
      fi
    elif command -v wget >/dev/null 2>&1; then
      if ! wget -O "$installer" "$MINIFORGE_URL"; then
        echo "Failed to download Miniforge from $MINIFORGE_URL" >&2
        exit 2
      fi
    else
      echo "Neither curl nor wget is available; cannot download Miniforge." >&2
      exit 2
    fi
    bash "$installer" -b -p "$prefix"
  fi
  echo "$prefix/bin/python"
}

if ! PYTHON_SELECTED="$(pick_python)"; then
  if [ "$BOOTSTRAP_PYTHON" = "1" ]; then
    PYTHON_SELECTED="$(bootstrap_python)"
  else
    echo "Python >= 3.8 not found. Set BOOTSTRAP_PYTHON=1 or provide PYTHON_BIN." >&2
    exit 2
  fi
fi

if [ -d "$VENV_DIR" ] && ! python_ok "$VENV_DIR/bin/python"; then
  stale_venv="${VENV_DIR}.incomplete.$(date +%Y%m%d_%H%M%S)"
  echo "Found incomplete virtualenv at $VENV_DIR; moving it to $stale_venv" >&2
  mv "$VENV_DIR" "$stale_venv"
fi

if [ ! -x "$VENV_DIR/bin/python" ]; then
  "$PYTHON_SELECTED" -m venv "$VENV_DIR"
fi

# shellcheck disable=SC1091
source "$VENV_DIR/bin/activate"
if ! python -m pip --version >/dev/null 2>&1; then
  python -m ensurepip --upgrade
fi
if [ "$UPGRADE_PIP" = "1" ]; then
  python -m pip install --timeout "$PIP_TIMEOUT" --retries "$PIP_RETRIES" -U pip
fi
python -m pip install --timeout "$PIP_TIMEOUT" --retries "$PIP_RETRIES" -U \
  "huggingface_hub>=0.23" "modelscope>=1.14"

python "$HERE/download_datasets.py" \
  --manifest "$HERE/ai4s_datasets_manifest.csv" \
  --dest-dir "${DEST_DIR:-/work/home/yiziqinx/ai4s/dataset}" \
  --check-deps

echo "Setup complete. Python: $VENV_DIR/bin/python"
