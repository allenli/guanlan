#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-release}"
APP="dist/观澜.app"
INFO="$APP/Contents/Info.plist"

"$ROOT/scripts/build_app.sh" "$CONFIG"

if [[ ! -d "$APP" ]]; then
  echo "错误：未找到 $APP" >&2
  exit 1
fi

VERSION="$(plutil -extract CFBundleShortVersionString raw "$INFO")"
ARCH="$(uname -m)"
ZIP="dist/Guanlan-${VERSION}-macOS-${ARCH}.zip"
SHA="${ZIP}.sha256"

PYTHON_BIN="$(command -v python3 || true)"
if [[ -z "$PYTHON_BIN" ]]; then
  echo "错误：需要 python3 来生成 UTF-8 兼容的 zip；请安装 Xcode Command Line Tools 或 Python 3。" >&2
  exit 1
fi

"$PYTHON_BIN" "$ROOT/scripts/package_zip.py" "$APP" "$ZIP"
rm -f "$SHA"
(
  cd "$ROOT/dist"
  shasum -a 256 "$(basename "$ZIP")" > "$(basename "$SHA")"
)

echo "==> Version: $VERSION ($ARCH)"
echo "==> Zip:     $ZIP"
echo "==> SHA-256: $SHA"
cat "$SHA"
echo "提示：本构建为 ad-hoc 签名，未经 Developer ID 公证；安装说明见 README。"
