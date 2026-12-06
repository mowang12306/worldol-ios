#!/usr/bin/env bash
# 资源准备（三种来源，按顺序尝试）：
#   1) 本地/仓库已有 game/            → 直接用
#   2) 仓库里有 game.zip              → 解压
#   3) 环境变量 WORLDOL_APK_URL 指向的 APK → 下载 APK，取出 assets/game.zip 再解压
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -f "game/server.mjs" ]; then
  echo "game/ 已就绪（$(find game -type f | wc -l | tr -d ' ') 个文件）"
  exit 0
fi

if [ -f "game.zip" ]; then
  mkdir -p game
  unzip -q -o game.zip -d .
  echo "已从 game.zip 解压 → game/（$(find game -type f | wc -l | tr -d ' ') 个文件）"
  exit 0
fi

APK_URL="${WORLDOL_APK_URL:-}"
if [ -n "$APK_URL" ]; then
  mkdir -p .cache game
  echo "下载 APK：$APK_URL"
  curl -fL --retry 3 --retry-delay 2 --connect-timeout 30 -o .cache/worldol.apk "$APK_URL"
  ls -lh .cache/worldol.apk
  unzip -q -o .cache/worldol.apk assets/game.zip -d .cache
  unzip -q -o .cache/game.zip -d game
  echo "OK ← APK 解包完成（$(find game -type f | wc -l | tr -d ' ') 个文件）"
  exit 0
fi

echo "找不到 game/、game.zip，也没有 WORLDOL_APK_URL，资源缺失" >&2
exit 1