#!/usr/bin/env bash
# 在 macOS 本地编译未签名 IPA（需要安装 Xcode 与 Command Line Tools）
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"
BUNDLE_ID="${1:-com.qingjian.reader}"
IPA_NAME="${2:-青简阅读器.ipa}"

if xcode-select -p >/dev/null 2>&1; then
  :
else
  echo "请先安装 Xcode 并运行 sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
  exit 1
fi

rm -rf build/DerivedData build/Payload
xcodebuild \
  -project QingJianReader.xcodeproj \
  -scheme QingJianReader \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
  clean build

mkdir -p build/Payload
cp -R "build/DerivedData/Build/Products/Release-iphoneos/QingJianReader.app" build/Payload/
(cd build && zip -qry "$IPA_NAME" Payload)
echo "已生成：$ROOT_DIR/build/$IPA_NAME"
shasum -a 256 "build/$IPA_NAME"
