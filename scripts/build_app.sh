#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
CONFIG="${1:-release}"
echo "==> Building Guanlan ($CONFIG)"
swift build -c "$CONFIG" --product Guanlan
BIN=".build/$CONFIG/Guanlan"
APP="dist/观澜.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Guanlan"
cp Support/Info.plist "$APP/Contents/Info.plist"
if [[ -f Support/AppIcon.icns ]]; then
  cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi
xattr -cr "$APP" 2>/dev/null || true
# 本地/开源发布使用 ad-hoc 签名；失败时直接报错，避免产出“看似已签名”的包。
codesign --force --deep --sign - "$APP" >/dev/null
echo "==> Built: $ROOT/$APP"
