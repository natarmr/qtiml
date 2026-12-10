// exc.s - minimal AArch64 exception vectors that print ESR/FAR over UART
    .section .text.exc, "ax"
    .global install_vbar
install_vbar:
    adrp    x0, vectors
    add     x0, x0, :lo12:vectors
    msr     vbar_el1, x0
    isb
    ret

// Each vector saves x0/x1, prints marker + ESR + FAR, then wfi-loop.
.macro VEC name, tag
    .balign 0x80
\name:
    stp     x0, x1, [sp, #-32]!
    mov     x1, #\tag
    bl      exc_report
    b       .
.endm

    .balign 0x800
vectors:
    VEC v00, 0x00
    VEC v01, 0x01
    VEC v02, 0x02
    VEC v03, 0x03
    VEC v04, 0x04
    VEC v05, 0x05
    VEC v06, 0x06
    VEC v07, 0x07
    VEC v08, 0x08
    VEC v09, 0x09
    VEC v10, 0x0a
    VEC v11, 0x0b
    VEC v12, 0x0c
    VEC v13, 0x0d
    VEC v14, 0x0e
    VEC v15, 0x0f
