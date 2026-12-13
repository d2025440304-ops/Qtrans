#!/bin/bash
# package-dmg.sh —— 构建 Release 并打包未公证 DMG（自用/小范围分发）
#
# 用法：
#   scripts/package-dmg.sh [版本号] [输出目录]
#   默认版本 0.1.0，输出名固定为 QuickTranslate-arm64.dmg（无版本号，官网的
#   releases/latest/download 链接不用随版本改；发新版时用同名资产覆盖 Release 即可）
#
# 说明：
# - 沿用项目现有的 ad-hoc 签名，未做 Apple 公证；别人首次打开需右键 →「打开」确认一次。
# - 派生数据放在 ~/Library（仓库在 iCloud 同步目录，构建产物会被打上 FinderInfo 导致签名异常，
#   与 scripts/qtrans 的处理一致）。
set -euo pipefail

VERSION="${1:-0.1.0}"
REPO_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${2:-$REPO_DIR/dist}"
BUILD_DIR="${QT_BUILD_DIR:-$HOME/Library/Developer/xcodebuild/QuickTranslate-dmg}"
APP="$BUILD_DIR/Build/Products/Release/QuickTranslate.app"
DMG="$OUT_DIR/QuickTranslate-arm64.dmg"

echo "==> 构建 Release（${VERSION}）"
xcodebuild build \
  -project "$REPO_DIR/QuickTranslate.xcodeproj" \
  -scheme QuickTranslate \
  -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$BUILD_DIR" \
  >/dev/null

[[ -d "$APP" ]] || { echo "未找到构建产物：$APP" >&2; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
cp "$REPO_DIR/scripts/安装.command" "$STAGE/安装.command"
chmod +x "$STAGE/安装.command"
ln -s /Applications "$STAGE/Applications"

mkdir -p "$OUT_DIR"
echo "==> 打包 DMG 到 $DMG"
hdiutil create -volname QuickTranslate -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
ls -lh "$DMG"

# DMG 已生成：删掉构建目录里的产物副本，避免 Spotlight/Finder 把它当成另一个版本
rm -rf "$APP"
