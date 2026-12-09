#!/usr/bin/env bash
# a64build.sh - assemble a freestanding AArch64 .s into a runnable static ELF
# using llvm-mc + llvm-objcopy + tools/elf_pack.py (no AArch64 linker needed).
#
# Usage: tools/a64build.sh src.s out.elf [bss_bytes] [--rwx]
set -euo pipefail
src="$1"; out="$2"; bss="${3:-0}"; rwx="${4:-}"
tmp="$(mktemp -d /tmp/opencode/a64.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
llvm-mc -triple aarch64-linux-gnu -filetype=obj "$src" -o "$tmp/o.o"
llvm-objcopy -O binary --only-section=.text "$tmp/o.o" "$tmp/t.bin"
entry="$(llvm-nm "$tmp/o.o" | awk '$3=="_start"{print $1; exit}')"
[ -n "$entry" ] || { echo "error: no _start symbol in $src" >&2; exit 1; }
python3 "$(dirname "$0")/elf_pack.py" --in "$tmp/t.bin" --out "$out" --bss "$bss" --entry "0x$entry" $rwx >/dev/null
chmod +x "$out"   # qemu-user requires at least one execute bit
echo "built $out"
