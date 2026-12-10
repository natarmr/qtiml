ENTRY(_start)
SECTIONS {
  . = 0x40010000;
  .text : { *(.text.start) *(.text .text.*) }
  .rodata : { *(.rodata .rodata.*) }
  .data : { *(.data .data.*) }
  .bss (NOLOAD) : ALIGN(16) { *(.bss .bss.*) *(COMMON) . = ALIGN(16); __stack_bottom = .; . += 0x20000; __stack_top = .; }
  _end = .;
  /DISCARD/ : { *(.comment .note.* .eh_frame .eh_frame.*) }
}
