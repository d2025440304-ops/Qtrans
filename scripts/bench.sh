#!/bin/bash
# bench.sh —— 可重复的「热键 → 窗口上屏」延迟基线
#
# 用法：
#   scripts/bench.sh                构建 Release 并采集 10 次（需要辅助功能授权）
#   scripts/bench.sh -n 20          采集 20 次
#   scripts/bench.sh --manual       不合成按键，按提示手动按热键
#   scripts/bench.sh --no-build     复用上次构建
#   scripts/bench.sh --debug        使用 Debug 构建
#
# 说明：
# - 会退出当前运行的 QuickTranslate，改用独立派生数据目录里的构建，
#   采集结束后默认重新打开 /Applications 中的版本（--keep 可跳过）。
# - 自动模式要求运行本脚本的终端在「系统设置 → 隐私与安全性 → 辅助功能」中勾选；
#   否则请用 --manual。
# - 指标含义：
#   WindowOrderedOnScreen  makeKeyAndOrderFront 返回（窗口已排序，尚未绘制）
#   WindowVisible          occlusionState 变为可见（更接近用户看到窗口）
#   InputFocus             窗口成为 key（可输入）
set -euo pipefail

REPO_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${QT_BENCH_BUILD_DIR:-$HOME/Library/Developer/xcodebuild/QuickTranslate-bench}"
COUNT=10
INTERVAL=1.2
MODE=auto
DO_BUILD=1
CONFIG=Release
KEEP=0
RESTORED=0
LOG="${TMPDIR:-/tmp}/quicktranslate-bench-$$.log"
SAMPLES="${TMPDIR:-/tmp}/quicktranslate-bench-$$.samples"

usage() {
  cat <<EOF
用法: scripts/bench.sh [-n 次数] [-i 间隔秒] [--auto|--manual] [--no-build] [--debug] [--keep]
  -n N        采集 N 次窗口显示（默认 10）
  -i S        每次显示前的等待秒数（默认 1.2）
  --auto      合成 ⌃⌘M（默认；需辅助功能授权）
  --manual    手动按热键
  --no-build  复用已有构建
  --debug     使用 Debug 构建
  --keep      结束后不重新打开 /Applications 版本
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    -n) COUNT="${2:?}"; shift 2 ;;
    -i) INTERVAL="${2:?}"; shift 2 ;;
    --auto) MODE=auto; shift ;;
    --manual) MODE=manual; shift ;;
    --no-build) DO_BUILD=0; shift ;;
    --debug) CONFIG=Debug; shift ;;
    --keep) KEEP=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "未知参数: $1" >&2; usage; exit 2 ;;
  esac
done

APP="$BUILD_DIR/Build/Products/$CONFIG/QuickTranslate.app"

quit_app() {
  osascript -e 'tell application id "com.dai.quicktranslate" to quit' >/dev/null 2>&1 || true
  for _ in $(seq 1 15); do
    pgrep -xq QuickTranslate || return 0
    sleep 0.2
  done
  pkill -x QuickTranslate 2>/dev/null || true
  sleep 0.3
}

restore_app() {
  if [ "$KEEP" -eq 1 ] || [ "$RESTORED" -eq 1 ]; then
    return 0
  fi
  RESTORED=1
  if [ -d "/Applications/QuickTranslate.app" ]; then
    quit_app
    open "/Applications/QuickTranslate.app"
    echo "==> 已恢复 /Applications/QuickTranslate.app"
  fi
}

cleanup() {
  if [ -n "${LOGPID:-}" ]; then
    kill "$LOGPID" 2>/dev/null || true
  fi
  # 中途失败（如缺少辅助功能权限）也要把用户原有实例恢复回来。
  restore_app
}
trap cleanup EXIT

if [ "$DO_BUILD" -eq 1 ]; then
  echo "==> 构建 ${CONFIG}（${BUILD_DIR}）"
  xcodebuild \
    -project "$REPO_DIR/QuickTranslate.xcodeproj" \
    -scheme QuickTranslate \
    -configuration "$CONFIG" \
    -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$BUILD_DIR" \
    -quiet build
fi

[ -d "$APP" ] || { echo "❌ 找不到 ${APP}，请先去掉 --no-build 构建一次" >&2; exit 1; }

echo "==> 退出当前实例并启动基准构建"
quit_app
: > "$LOG"
# perf 日志为 info 级别，必须显式 --level info；路径写全避免 shell 内建命令冲突。
/usr/bin/log stream --level info --style compact --predicate 'process == "QuickTranslate"' > "$LOG" 2>&1 &
LOGPID=$!
disown "$LOGPID" 2>/dev/null || true
sleep 1
open "$APP"

for _ in $(seq 1 50); do
  grep -q "Global hotkey registered" "$LOG" && break
  sleep 0.2
done
if ! grep -q "Global hotkey registered" "$LOG"; then
  echo "⚠️ 未在日志中看到热键注册成功，结果可能为空（查看 ${LOG}）" >&2
fi

if [ "$MODE" = auto ]; then
  echo "==> 自动合成 ⌃⌘M × $COUNT"
  if ! swift "$REPO_DIR/scripts/send-hotkey.swift" "$COUNT" "$INTERVAL"; then
    echo
    echo "❌ 无法合成热键：请把运行本脚本的终端加入「系统设置 → 隐私与安全性 → 辅助功能」，" >&2
    echo "   或改用 scripts/bench.sh --manual。" >&2
    exit 2
  fi
else
  echo "==> 请手动按 ⌃⌘M $COUNT 次。每次窗口出现后按 Esc 关闭，再按下一次。"
  deadline=$((SECONDS + 240))
  while :; do
    samples=$(grep -c "Hotkey->WindowVisible latency" "$LOG" || true)
    [ "$samples" -ge "$COUNT" ] && break
    if [ "$SECONDS" -ge "$deadline" ]; then
      echo "⚠️ 等待超时，已采集 $samples 次" >&2
      break
    fi
    sleep 0.2
  done
fi

sleep 0.5
cleanup
LOGPID=""

visible=$(grep -o "Hotkey->WindowVisible latency: [0-9.]*" "$LOG" | awk '{print $3}' || true)
ordered=$(grep -o "Hotkey->WindowOrderedOnScreen latency: [0-9.]*" "$LOG" | awk '{print $3}' || true)
focus=$(grep -o "Hotkey->InputFocus latency: [0-9.]*" "$LOG" | awk '{print $3}' || true)

stats() {
  local name="$1" data="$2"
  if [ -z "$data" ]; then
    echo "$name: 无样本"
    return
  fi
  printf '%s\n' "$data" | sort -n | awk -v name="$name" '
    { a[NR] = $1 }
    END {
      if (NR == 0) { printf "%s: 无样本\n", name; exit }
      p50 = a[int((NR + 1) * 0.5)]
      p95 = a[int((NR + 1) * 0.95)]
      printf "%s: n=%d  p50=%.1f ms  p95=%.1f ms  min=%.1f  max=%.1f\n",
        name, NR, p50, p95, a[1], a[NR]
    }'
}

echo
echo "==> 结果（${CONFIG}）"
stats "WindowVisible       " "$visible"
stats "WindowOrderedOnScreen" "$ordered"
stats "InputFocus          " "$focus"
echo
echo "完整日志：$LOG"

restore_app
