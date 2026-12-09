#!/bin/bash
# 安装 QuickTranslate：让用户选择装到 /Applications（需密码）或 ~/Applications（免密），
# 覆盖旧版、解除隔离属性并启动。
# 在 DMG 中双击运行（会打开终端执行）；需要管理员密码时系统会弹窗。
# 位置约定：必须与 QuickTranslate.app 放在同一目录（DMG 根目录）运行。
set -e

DIR="$(cd "$(dirname "$0")" && pwd)"
SRC="$DIR/QuickTranslate.app"
DST="/Applications/QuickTranslate.app"
TMP_DST="/Applications/QuickTranslate.app.tmp"

if [[ ! -d "$SRC" ]]; then
  echo "没有找到 QuickTranslate.app。请在打开的 DMG 窗口里双击本文件，不要单独移动它。" >&2
  exit 1
fi

echo "==> 退出正在运行的 QuickTranslate（如有）…"
osascript -e 'tell application "QuickTranslate" to quit' >/dev/null 2>&1 || true
sleep 1
pkill -x QuickTranslate 2>/dev/null || true

echo "选择安装位置（都会覆盖已有的旧版本）："
echo "  1) /Applications（系统应用目录，需要管理员密码）"
echo "  2) ~/Applications（个人目录，无需密码）"
printf "输入 1 或 2（直接回车默认 1）："
read -r CHOICE

if [[ "$CHOICE" == "2" ]]; then
  DST="$HOME/Applications/QuickTranslate.app"
  mkdir -p "$HOME/Applications"
  echo "==> 安装到 ~/Applications…"
  rm -rf "$DST"
  cp -R "$SRC" "$DST"
else
  echo "==> 安装到 /Applications（需要管理员密码，系统将弹窗）…"
  osascript -e "do shell script \"rm -rf '$TMP_DST' && cp -R '$SRC' '$TMP_DST' && rm -rf '$DST' && mv '$TMP_DST' '$DST'\" with administrator privileges"
fi

echo "==> 解除隔离属性…"
xattr -dr com.apple.quarantine "$DST" 2>/dev/null || true

echo "==> 启动 QuickTranslate…"
open "$DST"
echo "完成。之后按 ⌃⌘M 唤起翻译窗口。窗口保留在本终端，关闭即退出本脚本。"
