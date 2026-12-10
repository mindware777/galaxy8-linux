#!/usr/bin/env python3
"""Prepend a 64-byte arm64 Image header to out/uniLoader so kexec_file_load
accepts it (uniLoader is built POSITION_INDEPENDENT, which drops its own
header). Usage: wrap-uniloader.py <uniLoader> <out.img>"""
import struct, sys
b = open(sys.argv[1], 'rb').read()
size = (len(b) + 64 + (2 << 20) + 0xfff) & ~0xfff
hdr = struct.pack('<IIQQQQQQ4sI', 0x14000010,  # b +64 (to uniLoader offset 0)
                  0, 0, size, 0xa, 0, 0, 0, b'ARM\x64', 0)
open(sys.argv[2], 'wb').write(hdr + b)
