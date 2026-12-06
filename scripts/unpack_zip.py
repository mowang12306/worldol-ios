#!/usr/bin/env python3
# 解压 Windows 打包的 zip：里面的中文文件名是 GBK，未打 UTF-8 标记，
# macOS 的 unzip 会按 CP437 解读导致写盘失败。这里重新按 GBK 解码后再落盘。
import os
import sys
import zipfile

src, dst = sys.argv[1], sys.argv[2]
os.makedirs(dst, exist_ok=True)

zf = zipfile.ZipFile(src)
count = 0
for info in zf.infolist():
    name = info.filename
    if not (info.flag_bits & 0x800):
        try:
            name = name.encode('cp437').decode('gbk')
        except Exception:
            pass
    name = name.replace('\\', '/').lstrip('/')
    if not name:
        continue
    if name.endswith('/'):
        os.makedirs(os.path.join(dst, name), exist_ok=True)
        continue
    target = os.path.join(dst, name)
    os.makedirs(os.path.dirname(target) or dst, exist_ok=True)
    try:
        fd = open(target, 'wb')
    except OSError:
        # 仍有非法字符时退化为 ASCII 文件名，保证解压不中断
        base = os.path.basename(name)
        ascii_base = base.encode('ascii', 'ignore').decode() or ('file_%d' % count)
        target = os.path.join(os.path.dirname(target) or dst, ascii_base)
        fd = open(target, 'wb')
    with zf.open(info) as fsrc, fd:
        while True:
            chunk = fsrc.read(1 << 20)
            if not chunk:
                break
            fd.write(chunk)
    count += 1

print('解压完成：%d 个文件 → %s' % (count, dst))