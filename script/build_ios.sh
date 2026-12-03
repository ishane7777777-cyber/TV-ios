#!/bin/bash
# LibreTV iOS 构建辅助脚本
#
# 用法：
#   ./script/build_ios.sh list     列出 schemes 和构建配置
#   ./script/build_ios.sh sim      模拟器构建（验证工程能编译，不需要签名）
#   ./script/build_ios.sh device   真机 Release 构建（需先在 Xcode 配好签名）
#
# 前置：已安装 Xcode 并执行过：
#   sudo xcode-select -s /Applications/Xcode.app/Contents/Developer

set -e
cd "$(dirname "$0")/.."

PROJ="LibreTV.xcodeproj"
SCHEME="LibreTV"

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "❌ 未找到 xcodebuild（当前只有 Command Line Tools）。"
  echo "   请先从 App Store 安装 Xcode，然后执行："
  echo "     sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
  exit 1
fi

case "${1:-list}" in
  list)
    xcodebuild -list -project "$PROJ"
    ;;
  sim)
    echo "▶  构建 iOS 模拟器版本（验证编译，免签名）..."
    xcodebuild -project "$PROJ" -scheme "$SCHEME" \
      -sdk iphonesimulator \
      -destination 'generic/platform=iOS Simulator' \
      build
    echo "✅ 模拟器构建成功，工程可正常编译。"
    ;;
  device)
    echo "▶  构建真机版本（需已在 Xcode 的 Signing & Capabilities 选好团队）..."
    xcodebuild -project "$PROJ" -scheme "$SCHEME" \
      -sdk iphoneos \
      -destination 'generic/platform=iOS' \
      -configuration Release \
      build
    echo "✅ 真机构建成功。"
    ;;
  *)
    echo "用法: $0 [list|sim|device]"
    exit 1
    ;;
esac
