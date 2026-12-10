ENTRY(_start)
SECTIONS {
  . = 0x40000000;
  .text : { *(.text.start) *(.text .text.*) }
  .rodata : { *(.rodata .rodata.*) }
  .data : { *(.data .data.*) }
  .bss (NOLOAD) : ALIGN(16) {
    *(.bss .bss.*) *(COMMON)
    . = ALIGN(16);
    __stack_bottom = .;
    . += 0x40000;            // 256 KiB boot stack
    __stack_top = .;
  }
  /DISCARD/ : { *(.comment .note.* .eh_frame .eh_frame.*) }
}
