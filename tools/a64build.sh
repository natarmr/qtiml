#!/usr/bin/env bash
# a64build.sh - build a freestanding AArch64 .s or .c into a static ELF.
# .s : llvm-mc + elf_pack.py (flat binary).
# .c : clang + rust's ld.lld + linker script (handles ADRP relocations).
set -euo pipefail
src="$1"; out="$2"; bss="${3:-0}"; rwx="${4:-}"
tmp="$(mktemp -d /tmp/opencode/a64.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
LLD="${LLD:-/home/zirmythen/.rustup/toolchains/stable-x86_64-unknown-linux-gnu/lib/rustlib/x86_64-unknown-linux-gnu/bin/gcc-ld/ld.lld}"
case "$src" in
  *.c)
    clang --target=aarch64-linux-gnu -ffreestanding -nostdlib -fno-builtin -fno-stack-protector \
          -O2 -c "$src" -o "$tmp/o.o"
    cat > "$tmp/link.ld" <<'EOF'
ENTRY(_start)
SECTIONS {
  . = 0x400000;
  .text : { *(.text .text.* .rodata .rodata.*) } :rx
  . = ALIGN(4096);
  .data : { *(.data .data.*) } :rw
  .bss (NOLOAD) : { *(.bss .bss.*) } :rw
  /DISCARD/ : { *(.comment .note.* .eh_frame .eh_frame.*) }
}
EOF
    "$LLD" -m aarch64linux -T "$tmp/link.ld" -z max-page-size=4096 \
           "$tmp/o.o" -o "$out"
    chmod +x "$out"
    ;;
  *.s)
    llvm-mc -triple aarch64-linux-gnu -filetype=obj "$src" -o "$tmp/o.o"
    llvm-objcopy -O binary --only-section=.text "$tmp/o.o" "$tmp/t.bin"
    entry="$(llvm-nm "$tmp/o.o" | awk '$3=="_start"{print $1; exit}')"
    [ -n "$entry" ] || { echo "error: no _start symbol in $src" >&2; exit 1; }
    python3 "$(dirname "$0")/elf_pack.py" --in "$tmp/t.bin" --out "$out" \
        --bss "$bss" --entry "0x$entry" $rwx >/dev/null
    chmod +x "$out"
    ;;
  *) echo "error: unknown source type: $src" >&2; exit 1 ;;
esac
echo "built $out"
