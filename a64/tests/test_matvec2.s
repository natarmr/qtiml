// Self-contained 2-block matvec test: 1 row, K=64, hardcoded weights/scales.
    .include "/home/zirmythen/Code/unoqML/a64/src/matvec.s"
    .text
    .global _start
_start:
    sub sp, sp, #256
    adr x0, xvals
    mov x1, #64
    add x2, sp, #0        // q
    add x3, sp, #64       // s
    bl quantize_x_q8_0
    adr x1, wrow
    add x2, sp, #0
    add x3, sp, #64
    add x0, sp, #128      // out
    mov x4, #1
    mov x5, #64
    bl matvec_q8_0
    // dump q(64) + s(8) + out(4) as one contiguous block from sp+0..sp+75
    // copy out into sp+72 first
    ldr s0, [sp, #128]
    str s0, [sp, #72]
    mov x0,#1
    add x1,sp,#0
    mov x2,#76
    mov x8,#64
    svc #0
    mov x0,#0
    mov x8,#93
    svc #0

xvals: .fill 64, 4, 0x3f000000       // 64 x 0.5f
wrow:  .fill 64, 1, 1                // 64 weights = +1
       .short 0x3c00, 0x3c00, 0x3c00, 0x3c00   // fp16 1.0 x4
