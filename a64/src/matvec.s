// matvec.s - AArch64 Q8_0 matvec (v2 FP16 scales), scalar quantize + NEON dot
    .text

// quantize_x_q8_0: x0=x, x1=K, x2=q(int8*), x3=s(float*)
// Scalar implementation (obviously correct; optimize later).
quantize_x_q8_0:
    stp     x19, x20, [sp, #-64]!
    stp     x21, x22, [sp, #16]
    stp     x23, x24, [sp, #32]
    stp     x25, x30, [sp, #48]
    mov     x19, x0
    mov     x20, x1
    mov     x21, x2
    mov     x22, x3
    lsr     x23, x20, #5                // nb
    cbz     x23, Lq_done
    mov     x24, #0                     // block
Lq_blk:
    cmp     x24, x23
    b.hs    Lq_done
    // max |x|
    movz    w8, #0                      // max = 0.0f
    fmov    s8, w8
    mov     x25, #0
Lq_max:
    ldr     s0, [x19, x25, lsl #2]
    fabs    s0, s0
    fcmp    s0, s8
    b.ls    1f
    fmov    s8, s0
1:  add     x25, x25, #1
    cmp     x25, #32
    b.lo    Lq_max
    // s = max/127 ; bits 1/127 = 0x3c010204
    movz    w9, #0x0204
    movk    w9, #0x3c01, lsl #16         // 1/127 = 0x3c010204
    fmov    s9, w9
    fmul    s9, s8, s9
    str     s9, [x22, x24, lsl #2]
    // inv = 127/max (bits 0x42fe0000)
    movz    w9, #0x42fe, lsl #16
    fmov    s10, w9
    fdiv    s10, s10, s8
    mov     x25, #0
Lq_q:
    ldr     s0, [x19, x25, lsl #2]
    fmul    s0, s0, s10
    frintn  s0, s0                      // RNE
    fcvtas  w9, s0                      // int (ties away, but value is integral)
    cmp     w9, #127
    b.le    1f
    mov     w9, #127
1:  cmp     w9, #-127
    b.ge    2f
    mov     w9, #-127
2:  strb    w9, [x21, x25]
    add     x25, x25, #1
    cmp     x25, #32
    b.lo    Lq_q
    add     x24, x24, #1
    add     x19, x19, #128
    add     x21, x21, #32
    b       Lq_blk
Lq_done:
    ldp     x25, x30, [sp, #48]
    ldp     x23, x24, [sp, #32]
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp]
    add     sp, sp, #64
    ret

// fp16 bits in w0 -> s0
fh2f:
    and     w0, w0, #0xffff
    lsr     w5, w0, #15
    and     w0, w0, #0x7fff
    lsl     w0, w0, #13
    lsl     w5, w5, #16
    orr     w0, w0, w5
    fmov    s0, w0
    movz    w5, #0x7780, lsl #16
    fmov    s2, w5
    fmul    s0, s0, s2
    ret

// matvec_q8_0: x0=out, x1=w, x2=xq, x3=xs, x4=M, x5=K
matvec_q8_0:
    stp     x19, x20, [sp, #-96]!
    stp     x21, x22, [sp, #16]
    stp     x23, x24, [sp, #32]
    stp     x25, x30, [sp, #48]
    stp     d8, d9, [sp, #64]
    mov     x19, x0
    mov     x20, x1
    mov     x21, x2
    mov     x22, x3
    mov     x23, x4
    mov     x24, x5
    add     x25, x24, x24, lsr #4       // row_stride
    lsr     x26, x24, #5                // nb
    mov     x6, #0                      // row
Lm_row:
    cmp     x6, x23
    b.hs    Lm_done
    mov     x7, x20                     // w row
    add     x8, x20, x24                // scales
    fmov    s8, wzr                     // sum
    mov     x9, #0                      // block
Lm_blk:
    cmp     x9, x26
    b.hs    Lm_store
    // dot of 32 int8 pairs -> int32 (scalar, correct; NEON later)
    add     x11, x7, x9, lsl #5
    add     x12, x21, x9, lsl #5
    mov     w10, #0
    mov     x13, #0
Ldot: ldrsb   w14, [x11, x13]
    ldrsb   w15, [x12, x13]
    madd    w10, w14, w15, w10
    add     x13, x13, #1
    cmp     x13, #32
    b.lo    Ldot
    scvtf   s9, w10
    ldrh    w0, [x8, x9, lsl #1]
    bl      fh2f                        // s0 = w scale
    fmul    s9, s9, s0
    ldr     s0, [x22, x9, lsl #2]
    fmul    s9, s9, s0
    fadd    s8, s8, s9
    add     x9, x9, #1
    b       Lm_blk
Lm_store:
    str     s8, [x19, x6, lsl #2]
    add     x20, x20, x25
    add     x6, x6, #1
    b       Lm_row
Lm_done:
    ldp     d8, d9, [sp, #64]
    ldp     x25, x30, [sp, #48]
    ldp     x23, x24, [sp, #32]
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp]
    add     sp, sp, #96
    ret
