#!/usr/bin/env python3
"""把服务端脚本里的 Unicode 属性转义（\\p{...}）换成显式码点区间。

原因：nodejs-mobile 的 iOS 构建是用 small-icu 编的，V8 里没有 Unicode 属性表，
`/^[\\p{L}\\p{N}_-]+$/u` 这种正则在**编译期**就抛
    SyntaxError: Invalid regular expression: Invalid property name in character class
整个 server.mjs 直接加载失败（实测 iOS 真机：node_start 返回 1，端口不通）。

换成等价的码点区间后完全不依赖 ICU 数据，桌面 Node 与 iOS Node 行为一致。
用法：python3 scripts/patch-unicode-regex.py game
"""
import os
import re
import sys

# 顺序有讲究：先换复合字符类，再换单属性
RULES = [
    # 控制字符 + 代理项（原来的 /[\p{Cc}\p{Cs}]/u）
    (
        "[\\p{Cc}\\p{Cs}]",
        "[\\u0000-\\u001F\\u007F-\\u009F\\uD800-\\uDFFF]",
        "Cc/Cs → 控制字符 + 代理项区间",
    ),
    # 任何文字 + 任何数字 + 下划线 + 连字符（原来的 /^[\p{L}\p{N}_-]{1,32}$/u）
    (
        "[\\p{L}\\p{N}_-]",
        "[0-9A-Za-z_\\-"
        "\\u00C0-\\u024F"      # 拉丁字母补充 / 扩展
        "\\u3040-\\u30FF"      # 平假名 / 片假名
        "\\u3400-\\u4DBF"      # 中日韩扩展 A
        "\\u4E00-\\u9FFF"      # 中日韩统一表意文字
        "\\uF900-\\uFAFF"      # 兼容表意文字
        "\\uAC00-\\uD7AF"      # 谚文音节
        "]",
        "L/N → 字母数字码点区间",
    ),
]

SCAN_EXT = (".mjs", ".js", ".cjs")
SKIP_DIRS = {"node_modules", ".git", "client"}


def main() -> int:
    game_dir = sys.argv[1] if len(sys.argv) > 1 else "game"
    if not os.path.isdir(game_dir):
        print(f"[patch] 找不到目录：{game_dir}")
        return 1

    changed = []
    leftovers = []

    for root, dirs, files in os.walk(game_dir):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for name in files:
            if not name.endswith(SCAN_EXT):
                continue
            path = os.path.join(root, name)
            with open(path, "rb") as f:
                raw = f.read()
            try:
                text = raw.decode("utf-8")
            except UnicodeDecodeError:
                continue
            if "\\p{" not in text:
                continue

            new = text
            for old, repl, _label in RULES:
                new = new.replace(old, repl)

            if new != text:
                with open(path, "wb") as f:
                    f.write(new.encode("utf-8"))
                changed.append(os.path.relpath(path, game_dir))

            for m in re.finditer(r"\\p\{[^}]*\}", new):
                leftovers.append((os.path.relpath(path, game_dir), m.group(0)))

    for item in changed:
        print(f"[patch] 已改写：{item}")
    print(f"[patch] 共改写 {len(changed)} 个文件")

    if leftovers:
        print("[patch] ⚠ 仍有未处理的属性转义（iOS 上会语法报错）：")
        for path, token in leftovers:
            print(f"    {path}  {token}")
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())