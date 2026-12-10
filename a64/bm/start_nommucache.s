// start_nommucache.s - boot stub: stack + enable caches (no MMU, default map)
    .section .text.start, "ax"
    .global _start
_start:
    msr spsel, #1
    adrp x2, __stack_top
    add x2, x2, :lo12:__stack_top
    mov sp, x2
    // allow FP/SIMD at EL1
    mrs x1, cpacr_el1
    orr x1, x1, #(3<<20)
    msr cpacr_el1, x1
    isb
    // ---- flat 1GB-granule page tables (4 entries = 4GB) ----
    adrp x0, __pgtables
    add x0, x0, :lo12:__pgtables
    mov x2, #0
pt: cmp x2, #4
    b.eq pt2
    lsl x3, x2, #30
    mov x4, #0x401                      // AF | AP=EL1RW | valid
    orr x3, x3, x4
    str x3, [x0, x2, lsl #3]
    add x2, x2, #1
    b pt
pt2:
    movz x1, #0x00ff
    msr mair_el1, x1
    movz x1, #(32 | (2<<14) | (1<<8) | (1<<10) | (2<<12))
    msr tcr_el1, x1
    msr ttbr0_el1, x0
    isb
    mrs x1, sctlr_el1
    orr x1, x1, #1                      // M
    orr x1, x1, #4                      // C
    orr x1, x1, #(1<<12)                // I
    msr sctlr_el1, x1
    isb
    bl kmain
1: wfi
   b 1b
    .bss
    .balign 4096
__pgtables: .space 0x1000
