#!/usr/bin/env bash
# 下载 nodejs-mobile 的 iOS 运行时（NodeMobile），放进 libnode/。
# 只在 macOS 上编译时才需要；Windows 上跑不了这一步。
set -euo pipefail
cd "$(dirname "$0")/.."

VER="18.20.4"
URL="https://github.com/nodejs-mobile/nodejs-mobile/releases/download/v${VER}/nodejs-mobile-v${VER}-ios.zip"
CACHE=".cache"
ZIP="${CACHE}/nodejs-mobile-v${VER}-ios.zip"

mkdir -p "$CACHE" libnode

if [ -d "libnode/NodeMobile.xcframework" ] || [ -d "libnode/NodeMobile.framework" ]; then
  echo "NodeMobile 已存在，跳过下载"
  exit 0
fi

if [ ! -f "$ZIP" ]; then
  echo "下载 NodeMobile ${VER}（约 49MB）…"
  curl -L --fail --retry 3 --progress-bar -o "$ZIP" "$URL"
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
unzip -q "$ZIP" -d "$TMP"

XCF="$(find "$TMP" -maxdepth 5 -name 'NodeMobile.xcframework' -type d | head -n 1 || true)"
if [ -n "$XCF" ]; then
  rm -rf "libnode/NodeMobile.xcframework"
  cp -R "$XCF" "libnode/NodeMobile.xcframework"
  echo "OK → libnode/NodeMobile.xcframework"
  exit 0
fi

FW="$(find "$TMP" -maxdepth 5 -name 'NodeMobile.framework' -type d -path '*iphoneos*' | head -n 1 || true)"
if [ -z "$FW" ]; then
  FW="$(find "$TMP" -maxdepth 5 -name 'NodeMobile.framework' -type d | head -n 1 || true)"
fi
if [ -z "$FW" ]; then
  echo "压缩包里没找到 NodeMobile.framework / .xcframework" >&2
  exit 1
fi

# 只有 .framework 时手工包一层 xcframework，方便 XcodeGen 引用
XDIR="libnode/NodeMobile.xcframework"
rm -rf "$XDIR"
mkdir -p "$XDIR/ios-arm64"
cp -R "$FW" "$XDIR/ios-arm64/NodeMobile.framework"
cat > "$XDIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>AvailableLibraries</key>
	<array>
		<dict>
			<key>LibraryIdentifier</key>
			<string>ios-arm64</string>
			<key>LibraryPath</key>
			<string>NodeMobile.framework</string>
			<key>SupportedArchitectures</key>
			<array>
				<string>arm64</string>
			</array>
			<key>SupportedPlatform</key>
			<string>ios</string>
		</dict>
	</array>
	<key>CFBundlePackageType</key>
	<string>XFWK</string>
	<key>XCFrameworkFormatVersion</key>
	<string>1.0</string>
</dict>
</plist>
PLIST
echo "OK → $XDIR（由 .framework 手工封装）"