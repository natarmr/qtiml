// ============================================================================
// matvec.s - AArch64 Q8_0 matvec for .asmbin v2 (FP16 block scales)
//
// quantize_x_q8_0(x, K, q, s): s[b]=max|x|/127; q=round(x/s) clamped [-127,127]
// matvec_q8_0(out, w, xq, xs, M, K):
//   out[m] = sum_b dot32(w_row[b*32..], xq[b*32..]) * wscale_fp16[b] * xs[b]
//   Row stride = K + K/16; fp16 scales at w_row + K.
// ============================================================================

    .text

// ---------------------------------------------------------------------------
// quantize_x_q8_0: x0=x, x1=K, x2=q(int8), x3=s(float)
// ---------------------------------------------------------------------------
quantize_x_q8_0:
    stp     x19, x20, [sp, #-64]!
    stp     x21, x22, [sp, #16]
    stp     x23, x30, [sp, #32]
    mov     x19, x0
    mov     x20, x1
    mov     x21, x2
    mov     x22, x3
    lsr     x23, x20, #5
    cbz     x23, Lq_done
    mov     x7, #0
Lq_block:
    cmp     x7, x23
    b.hs    Lq_done
    movi    v0.16b, #0
    ldr     q1, [x19]
    ldr     q2, [x19, #16]
    fabs    v1.4s, v1.4s
    fabs    v2.4s, v2.4s
    fmax    v0.4s, v0.4s, v1.4s
    fmax    v0.4s, v0.4s, v2.4s
    faddp   v0.4s, v0.4s, v0.4s
    faddp   v0.4s, v0.4s, v0.4s
    umov    w9, v0.s[0]
    fmov    s8, w9                      // max_abs
    movz    w10, #0x0102, lsl #16
    movk    w10, #0x3c01
    fmov    s9, w10
    fmul    s9, s8, s9
    str     s9, [x22, x7, lsl #2]
    cbz     w9, Lq_zero
    movz    w10, #0x42fe, lsl #16        // 127.0f
    fmov    s10, w10
    fdiv    s10, s10, s8
    dup     v10.4s, v10.s[0]
    ldr     q1, [x19]
    ldr     q2, [x19, #16]
    fmul    v1.4s, v1.4s, v10.4s
    fmul    v2.4s, v2.4s, v10.4s
    frintn  v1.4s, v1.4s               // RNE (matches x86 vcvtps2dq)
    frintn  v2.4s, v2.4s
    fcvtas  v1.4s, v1.4s
    fcvtas  v2.4s, v2.4s
    movi    v3.4s, #127
    mov     w11, #-127
    dup     v4.4s, w11
    smax    v1.4s, v1.4s, v4.4s
    smin    v1.4s, v1.4s, v3.4s
    smax    v2.4s, v2.4s, v4.4s
    smin    v2.4s, v2.4s, v3.4s
    uzp1    v1.8h, v1.8h, v2.8h
    uzp1    v1.16b, v1.16b, v1.16b
    str     q1, [x21]
Lq_zero:
    add     x7, x7, #1
    add     x19, x19, #32
    add     x21, x21, #32
    b       Lq_block
Lq_done:
    ldp     x23, x30, [sp, #32]
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp]
    add     sp, sp, #64
    ret

// ---------------------------------------------------------------------------
// fp16_to_f32: w0 = half bits -> s0 = float (exact, handles subnormals)
// exact for all finite halves by shifting into fp32 and scaling by 2^112.
// Leaves w0's value in s0; clobbers w0/w2/s0.
// ---------------------------------------------------------------------------
fh2f:
    and     w0, w0, #0xffff
    lsr     w2, w0, #15
    and     w0, w0, #0x7fff
    lsl     w0, w0, #13
    lsl     w2, w2, #16
    orr     w0, w0, w2
    fmov    s0, w0
    movz    w2, #0x7780, lsl #16
    fmov    s2, w2
    fmul    s0, s0, s2
    ret

// ---------------------------------------------------------------------------
// matvec_q8_0: x0=out, x1=w, x2=xq, x3=xs, x4=M, x5=K
// ---------------------------------------------------------------------------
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
    add     x25, x24, x24, lsr #4       // row_stride = K+K/16
    lsr     x26, x24, #5                // nb
    mov     x6, #0                      // row
Lm_row:
    cmp     x6, x23
    b.hs    Lm_done
    mov     x7, x20                     // w row
    add     x8, x20, x24                // fp16 scale ptr
    movi    v8.16b, #0                  // float sum (s8)
    mov     x9, #0                      // block
Lm_blk:
    cmp     x9, x26
    b.hs    Lm_store
    add     x11, x7, x9, lsl #5
    ldr     q1, [x11]                   // 32 weights
    add     x11, x21, x9, lsl #5
    ldr     q2, [x11]                   // 32 activations
    smull   v3.8h, v1.8b, v2.8b
    smull2  v4.8h, v1.16b, v2.16b
    saddlp  v3.4s, v3.8h
    saddlp  v4.4s, v4.8h
    add     v3.4s, v3.4s, v4.4s
    addp    v3.4s, v3.4s, v3.4s
    addp    v3.4s, v3.4s, v3.4s
    umov    w10, v3.s[0]
    scvtf   s9, w10                     // dot -> float (s9)
    ldrh    w0, [x8, x9, lsl #1]
    bl      fh2f                        // s0 = wscale
    fmul    s9, s9, s0                  // dot * wscale
    ldr     s0, [x22, x9, lsl #2]       // xs[b]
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
