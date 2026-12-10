#!/usr/bin/env python3
"""Wrap a linked AArch64 bare-metal ELF into an ARM64 Image for kexec -t Image."""
import struct, subprocess, sys
elf, out, base, text_off = sys.argv[1], sys.argv[2], int(sys.argv[3], 0), int(sys.argv[4], 0)
# flat binary of all PROGBITS sections in file order
subprocess.run(["llvm-objcopy", "-O", "binary", elf, out + ".raw"], check=True)
code = open(out + ".raw", "rb").read()
# ARM64 Image header (64 bytes): magic at 56, text_offset at 8, image_size at 16, flags=0 (LE,4K,low)
hdr = bytearray(64)
struct.pack_into("<Q", hdr, 8, text_off)
struct.pack_into("<Q", hdr, 16, len(code))
struct.pack_into("<Q", hdr, 24, 0)
hdr[56:60] = b"ARM\x64"
image = bytes(hdr) + b"\0" * (text_off - 64) + code
open(out, "wb").write(image)
print(f"{out}: {len(image)} bytes, load={base:#x}, entry={base+text_off:#x}")
