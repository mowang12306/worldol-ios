#!/usr/bin/env bash
# 一条命令出未签名 IPA： ./build-ipa.sh
# 需要：macOS + Xcode（命令行工具）+ xcodegen（brew install xcodegen）
set -euo pipefail
cd "$(dirname "$0")"

[ -f "game/server.mjs" ] || ./scripts/unpack-game.sh
if [ ! -d "libnode/NodeMobile.xcframework" ] && [ ! -d "libnode/NodeMobile.framework" ]; then
  ./scripts/fetch-nodejs-mobile.sh
fi

command -v xcodegen >/dev/null 2>&1 || { echo "缺 xcodegen：brew install xcodegen" >&2; exit 1; }
xcodegen generate

DEST="$PWD/build"
rm -rf "$DEST/Payload"
rm -f "$DEST"/*.ipa

xcodebuild \
  -project WorldOL.xcodeproj \
  -scheme WorldOL \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath "$DEST/DerivedData" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  ARCHS=arm64 \
  ONLY_ACTIVE_ARCH=NO \
  clean build

APP="$DEST/DerivedData/Build/Products/Release-iphoneos/WorldOL.app"
[ -d "$APP" ] || { echo "没产出 WorldOL.app" >&2; exit 1; }

mkdir -p "$DEST/Payload"
cp -R "$APP" "$DEST/Payload/"
(cd "$DEST" && rm -f "世界OL-妄想-unsigned.ipa" && zip -qry "世界OL-妄想-unsigned.ipa" Payload && rm -rf Payload)

echo ""
echo "完成：$DEST/世界OL-妄想-unsigned.ipa"
du -h "$DEST/世界OL-妄想-unsigned.ipa"