#!/usr/bin/env python3
"""Clear PF_W on the PT_DYNAMIC program header of a 64-bit little-endian ELF, in place.

xDL (built for Android/bionic) reads DT_SYMTAB/DT_STRTAB/DT_GNU_HASH from a loaded
library's .dynamic and adds the load bias itself. glibc instead relocates those entries
in place, so xDL would add the bias twice and crash in xdl_dynsym_load(). glibc >= 2.35
leaves .dynamic unrelocated (like bionic) when PT_DYNAMIC is not writable, so the image's
/system/lib64/liblzma.so gets this flag cleared after linking.
"""
import struct
import sys

PT_DYNAMIC = 2
PF_W = 2

path = sys.argv[1]
b = bytearray(open(path, "rb").read())
assert b[:4] == b"\x7fELF" and b[4] == 2 and b[5] == 1, "need ELF64 LE"
phoff = struct.unpack_from("<Q", b, 0x20)[0]
phentsize, phnum = struct.unpack_from("<HH", b, 0x36)
done = False
for i in range(phnum):
    off = phoff + i * phentsize
    p_type, p_flags = struct.unpack_from("<II", b, off)
    if p_type == PT_DYNAMIC:
        struct.pack_into("<I", b, off + 4, p_flags & ~PF_W)
        done = True
assert done, "no PT_DYNAMIC"
open(path, "wb").write(bytes(b))
