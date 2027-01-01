#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PYTHON_BIN="${PYTHON_BIN:-$(command -v python3 || true)}"
if [[ -z "$PYTHON_BIN" ]]; then
  echo "错误：需要 python3 来校验发布包。" >&2
  exit 1
fi
exec "$PYTHON_BIN" "$ROOT/scripts/verify_release.py" "$@"
