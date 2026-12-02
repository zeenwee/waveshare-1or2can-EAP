#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""校验读回的 ESP32 分区表。

用法: python verify-partition.py <读回的 partitions.bin>

只依赖标准库。读回文件必须是 esptool 从 0x8000 读出的至少 0x1000 字节。

判定标准（针对本固件包）:
  app0 起始地址 = 0x10000
  app0 大小     >= 0x1D0000 (1.82 MB) —— 实测为 0x300000 (3 MB)
  app0 起始地址必须等于 0x10000，否则本包的应用镜像不能直接写 0x10000。
"""
import struct
import sys

MIN_APP0 = 0x1D0000
EXPECT_APP0_ADDR = 0x10000


def parse(data):
    ents = []
    off = 0
    while off + 32 <= len(data):
        if data[off] != 0xAA or data[off + 1] != 0x50:
            break
        typ, sub, addr, size = struct.unpack_from('<BBII', data, off + 2)
        if typ == 0xFF:
            break
        label = data[off + 12:off + 28].split(b'\x00')[0].decode('ascii', 'replace')
        ents.append((typ, sub, addr, size, label))
        off += 32
    return ents


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    try:
        with open(sys.argv[1], 'rb') as fh:
            data = fh.read()
    except OSError as exc:
        print('[ERROR] 读不到文件: %s (%s)' % (sys.argv[1], exc))
        return 2

    ents = parse(data)
    print('=' * 68)
    print('分区表: %s  (%d 字节, 解析出 %d 条)' % (sys.argv[1], len(data), len(ents)))
    print('=' * 68)
    for typ, sub, addr, size, label in ents:
        print('  type=0x%02X sub=0x%02X addr=0x%06X size=0x%06X  %s'
              % (typ, sub, addr, size, label))

    apps = [(addr, size, label) for typ, _sub, addr, size, label in ents if typ == 0x00]
    if not apps:
        print('\n[FAIL] 没有解析出任何 APP 分区 —— 文件可能不是分区表。')
        return 1

    apps.sort()
    app0_addr, app0_size, _ = apps[0]
    print('')
    ok = True
    if app0_addr != EXPECT_APP0_ADDR:
        print('[FAIL] app0 起始地址 = 0x%06X，本包要求 0x%06X。' % (app0_addr, EXPECT_APP0_ADDR))
        print('       不要把 app.bin 直接写 0x10000；先按本板实际布局调整烧录地址。')
        ok = False
    else:
        print('[ OK ] app0 起始地址 0x%06X 与本包一致' % app0_addr)

    if app0_size < MIN_APP0:
        print('[FAIL] app0 大小 = 0x%06X (%.2f MB) < 需要的 0x%06X (1.82 MB)。'
              % (app0_size, app0_size / 1048576.0, MIN_APP0))
        ok = False
    else:
        print('[ OK ] app0 大小 0x%06X (%.2f MB) >= 1.82 MB，装得下本包镜像'
              % (app0_size, app0_size / 1048576.0))

    print('')
    print('[RESULT] ' + ('全部通过，可以按 FLASH-RS485CAN.bat 继续。' if ok
                         else '不通过，请勿继续烧录 app0。'))
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
