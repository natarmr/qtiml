// start.s - bare-metal entry, MMU/cache setup, QEMU virt (Cortex-A53, EL1)
// Page tables: L0 (1 page) -> L1 (1 page) -> 4x L2 (2MB blocks), 24KB total.
    .section .text.start, "ax"
    .global _start
_start:
    msr     spsel, #1                  // SP_EL1
    adrp    x2, __stack_top
    add     x2, x2, :lo12:__stack_top
    mov     sp, x2
    bl      kmain
1:  wfi
    b       1b

    .bss
    .balign 4096
__pgtables: .space 0x6000
