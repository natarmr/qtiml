#!/usr/bin/env python3
"""elf_pack.py - wrap a flat binary into a minimal static ELF64 EXEC.

We have no AArch64 linker on the dev laptop (GNU ld/gold are x86-only), so
freestanding test binaries are assembled with llvm-mc, flattened with
llvm-objcopy, and wrapped here. One PT_LOAD (RX) for the image; an optional
zero-filled .bss PT_LOAD (RW) follows it.

Usage:
  elf_pack.py --in flat.bin --out prog.elf [--base 0x400000]
              [--entry 0] [--bss SIZE] [--machine aarch64|x86_64]
"""
import argparse
import struct

MACHINES = {"aarch64": 183, "x86_64": 62}


def build(image: bytes, base: int, entry: int, bss: int, machine: int, rwx: bool = False) -> bytes:
    ehsize, phentsize = 64, 56
    nph = 2 if bss else 1
    off = ehsize + nph * phentsize
    # keep the load address page-aligned; place file data at `off`
    vaddr = base + off
    entry_addr = vaddr + entry

    flags = 7 if rwx else 5
    phdrs = struct.pack(
        "<IIQQQQQQ", 1, flags, off, vaddr, vaddr, len(image), len(image), 0x1000
    )
    if bss:
        baddr = (vaddr + len(image) + 0xFFF) & ~0xFFF
        phdrs += struct.pack(
            "<IIQQQQQQ", 1, 6, off + len(image), baddr, baddr, 0, bss, 0x1000
        )

    ehdr = struct.pack(
        "<16sHHIQQQIHHHHHH",
        b"\x7fELF\x02\x01\x01" + b"\0" * 9,
        2,          # ET_EXEC
        machine,
        1,          # version
        entry_addr, # e_entry
        ehsize,     # e_phoff
        0,          # e_shoff
        0,          # e_flags
        ehsize,
        phentsize,
        nph,
        0, 0, 0,    # shentsize, shnum, shstrndx
    )
    return ehdr + phdrs + image


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="inp", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--base", type=lambda s: int(s, 0), default=0x400000)
    ap.add_argument("--entry", type=lambda s: int(s, 0), default=0)
    ap.add_argument("--bss", type=lambda s: int(s, 0), default=0)
    ap.add_argument("--machine", choices=MACHINES, default="aarch64")
    ap.add_argument("--rwx", action="store_true", help="writable load segment (test binaries)")
    a = ap.parse_args()
    img = open(a.inp, "rb").read()
    elf = build(img, a.base, a.entry, a.bss, MACHINES[a.machine], a.rwx)
    open(a.out, "wb").write(elf)
    print(f"{a.out}: {len(elf)} bytes, image {len(img)} @ {a.base + 120:#x}")


if __name__ == "__main__":
    main()
