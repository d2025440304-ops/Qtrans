#!/bin/bash
# test.sh —— 一条命令完成构建、全量测试与警告汇总
#
# 用法：
#   scripts/test.sh              构建 + 跑全部测试
#   QT_BUILD_DIR=/tmp/qt scripts/test.sh
#
# 说明：派生数据默认放在 ~/Library（仓库位于 iCloud 同步目录，
# 构建产物在仓库内会被打上 FinderInfo 导致签名失败）。
set -euo pipefail

REPO_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${QT_BUILD_DIR:-$HOME/Library/Developer/xcodebuild/QuickTranslate-ci}"
LOG="${TMPDIR:-/tmp}/quicktranslate-test-$$.log"

echo "==> Build & test"
echo "    project: $REPO_DIR/QuickTranslate.xcodeproj"
echo "    derived: $BUILD_DIR"
echo

set +e
xcodebuild test \
  -project "$REPO_DIR/QuickTranslate.xcodeproj" \
  -scheme QuickTranslate \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$BUILD_DIR" \
  CODE_SIGNING_ALLOWED=NO 2>&1 | tee "$LOG"
status=${PIPESTATUS[0]}
set -e

warnings=$(grep -cE "\.swift:[0-9]+:[0-9]+: warning:" "$LOG" || true)
if [ "$warnings" -gt 0 ]; then
  echo
  echo "==> $warnings compiler warning(s):"
  grep -E "\.swift:[0-9]+:[0-9]+: warning:" "$LOG" | sed 's/^/    /'
fi

if [ "$status" -ne 0 ]; then
  echo
  echo "==> Failing tests:"
  sed -n '/Failing tests:/,$p' "$LOG" | head -20
  echo
  echo "❌ 测试失败（exit ${status}）。完整日志：${LOG}"
  exit "$status"
fi

# 删掉测试构建的产物副本，避免 Spotlight/Finder 把它当成另一个版本
rm -rf "$BUILD_DIR/Build/Products/Debug/QuickTranslate.app"

echo
echo "✅ 构建与测试通过，$warnings 条编译警告。日志：$LOG"
