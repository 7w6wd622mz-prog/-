#!/usr/bin/env bash
# 在 macOS + Xcode 15/16 上本地构建未签名 IPA（不代签名，产出的 ipa 交给全能签签名安装）
set -euo pipefail

cd "$(dirname "$0")/.."

xcodebuild \
  -project YinyuAccount.xcodeproj \
  -scheme YinyuAccount \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build

mkdir -p out/Payload
rm -rf out/Payload/YinyuAccount.app
cp -R build/Build/Products/Release-iphoneos/YinyuAccount.app out/Payload/
(
  cd out
  rm -f ../YinyuAccount-unsigned.ipa
  zip -qry ../YinyuAccount-unsigned.ipa Payload
)
ls -lh YinyuAccount-unsigned.ipa
echo "完成：YinyuAccount-unsigned.ipa（未签名，使用全能签签名安装）"
