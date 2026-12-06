#!/usr/bin/env bash
# 资源准备（三种来源，按顺序尝试）：
#   1) 已有 game/                     → 直接用
#   2) 仓库里 game.zip                 → 解压
#   3) 环境变量 WORLDOL_APK_URL 的 APK → 下载 APK，取出 assets/game.zip 再解压
# 解压后统一把 game-overlay/ 里的 iOS 专用文件（ios-bootstrap.cjs、VERSION）盖进去。
set -euo pipefail
cd "$(dirname "$0")/.."

unpack_zip() {  # $1 = zip, $2 = 目标目录
  if command -v python3 >/dev/null 2>&1; then
    python3 scripts/unpack_zip.py "$1" "$2"
  else
    mkdir -p "$2" && unzip -q -o "$1" -d "$2"
  fi
}

overlay() {
  if [ -d "game-overlay" ]; then
    cp -R game-overlay/. game/
  fi
  if [ ! -f "game/server.mjs" ]; then
    echo "game/server.mjs 缺失，资源不完整" >&2
    exit 1
  fi
  if [ ! -f "game/ios-bootstrap.cjs" ]; then
    echo "game/ios-bootstrap.cjs 缺失" >&2
    exit 1
  fi
}

install_from_zip() {  # $1 = zip
  rm -rf .cache/x
  mkdir -p .cache/x
  unpack_zip "$1" .cache/x
  if [ -f ".cache/x/game/server.mjs" ]; then
    rm -rf game && mv .cache/x/game game
  elif [ -f ".cache/x/server.mjs" ]; then
    rm -rf game && mv .cache/x game
  else
    echo "解压后找不到 server.mjs：" >&2
    ls -la .cache/x >&2 || true
    exit 1
  fi
  rm -rf .cache/x
  overlay
  echo "OK → game/（$(find game -type f | wc -l | tr -d ' ') 个文件）"
}

if [ -f "game/server.mjs" ]; then
  overlay
  echo "game/ 已就绪（$(find game -type f | wc -l | tr -d ' ') 个文件）"
  exit 0
fi

if [ -f "game.zip" ]; then
  install_from_zip game.zip
  exit 0
fi

APK_URL="${WORLDOL_APK_URL:-}"
if [ -n "$APK_URL" ]; then
  mkdir -p .cache
  echo "下载 APK：$APK_URL"
  curl -fL --retry 3 --retry-delay 2 --connect-timeout 30 -o .cache/worldol.apk "$APK_URL"
  ls -lh .cache/worldol.apk
  # -j 去掉目录层级，把 assets/game.zip 直接落到 .cache/
  unzip -q -o -j .cache/worldol.apk "assets/game.zip" -d .cache || true
  GZ=""
  if [ -f ".cache/game.zip" ]; then
    GZ=".cache/game.zip"
  elif [ -f ".cache/assets/game.zip" ]; then
    GZ=".cache/assets/game.zip"
  fi
  if [ -z "$GZ" ]; then
    echo "APK 里没找到 assets/game.zip" >&2
    unzip -l .cache/worldol.apk | grep -i 'game.zip' >&2 || true
    exit 1
  fi
  ls -lh "$GZ"
  install_from_zip "$GZ"
  exit 0
fi

echo "找不到 game/、game.zip，也没有 WORLDOL_APK_URL，资源缺失" >&2
exit 1