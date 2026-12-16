#!/usr/bin/env bash
# Regenerates the committed ELF fixtures (run by hand, in the commit image; build.sh does not).
#   sym.elf      shared object with a plain .symtab (debug info stripped)
#   sym_dbg.elf  fully stripped shared object whose symbols live only in an XZ-compressed
#                .gnu_debugdata section (Android "mini debuginfo")
# Both have e_entry set to hidden_fn's address, so the fuzz harness's probe lands on it.
# Copies go to mayhem/xdl_elf/testsuite/ as fuzz seeds.
set -euo pipefail
cd "$(dirname "$0")"
w=$(mktemp -d)
clang -O1 -g -fPIC -shared -o "$w/full.so" sym.c
objcopy --strip-debug "$w/full.so" "$w/sym.so"
objcopy --only-keep-debug "$w/full.so" "$w/dbg"
objcopy --strip-debug --remove-section .comment "$w/dbg" "$w/mini"
xz -k "$w/mini"
strip "$w/full.so" -o "$w/stripped.so"
objcopy --add-section .gnu_debugdata="$w/mini.xz" "$w/stripped.so" "$w/sym_dbg.so"
python3 - "$w/sym.so" "$w/sym_dbg.so" <<'PY'
import struct, subprocess, sys
val = None
for line in subprocess.check_output(["nm", sys.argv[1]], text=True).splitlines():
    p = line.split()
    if p[-1] == "hidden_fn":
        val = int(p[0], 16)
for f in sys.argv[1:]:
    b = bytearray(open(f, "rb").read())
    struct.pack_into("<Q", b, 24, val)  # Elf64_Ehdr.e_entry
    open(f, "wb").write(b)
PY
cp "$w/sym.so" sym.elf
cp "$w/sym_dbg.so" sym_dbg.elf
cp sym.elf sym_dbg.elf ../xdl_elf/testsuite/
nm -S sym.elf | grep -E ' (hidden_fn|other_hidden|pub)$'
rm -rf "$w"
