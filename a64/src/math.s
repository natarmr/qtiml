// ============================================================================
// math.s - AArch64 (NEON) port of shared/math.asm math primitives.
//
// Same polynomials / range reduction as the x86 kernels, 4-wide NEON instead
// of 8-wide AVX2. FMA maps to FMLA/FMLS/FMADD/FMSUB (AArch64 has fused ops),
// so the AVX2 (non-AVX1) rounding behaviour is reproduced.
//
// Functions (AAPCS64):
//   fast_expf_scalar : s0 -> s0
//   fast_sincos_f64  : d0 -> d0 = sin, d1 = cos   (clobbers x0, d0-d6)
//   fast_sincosf     : s0 -> s0 = sin, s1 = cos
//   log_f64          : d0 -> d0
//   exp_f64          : d0 -> d0
//   init_rope_freqs  : x0 = out, x1 = head_dim, s0 = rope_theta
//   compute_rope_cs  : x0 = cos_out, x1 = sin_out, x2 = inv_freq, x3 = half_dim, x4 = pos
//   rope_apply       : x0 = vec, x1 = cos, x2 = sin, x3 = n_heads, x4 = head_dim
//   rmsnorm          : x0 = out, x1 = x, x2 = w, x3 = n, s0 = eps
//   softmax          : x0 = x, x1 = n
//   silu_mul         : x0 = gate_inout, x1 = up, x2 = n
//   vec_add          : x0 = dst, x1 = src, x2 = n
//   argmax_f32       : x0 = x, x1 = n -> x0 = index
//   sample_top_p     : x0 = logits, x1 = probs, x2 = vocab, s0 = temp,
//                      s1 = topp, x3 = &rng_state -> x0 = token
// ============================================================================

    .text

// ---------------------------------------------------------------------------
// macros
// ---------------------------------------------------------------------------
// Broadcast a float32 constant into v<reg>.4s (clobbers x9, s31).
.macro VLDR reg, lbl
    adr     x9, \lbl
    ldr     s31, [x9]
    dup     v\reg\().4s, v31.s[0]
.endm

// Load a float64 constant into d<reg> (clobbers x9).
.macro DLDR reg, lbl
    adr     x9, \lbl
    ldr     d\reg, [x9]
.endm

// ---------------------------------------------------------------------------
// fast_expf4: v0.4s = exp(v0.4s). Clobbers v0-v5, x9, s31.
// Same constants and Horner order as fast_expf_avx2; each step is fused.
// ---------------------------------------------------------------------------
fast_expf4:
    VLDR    4, c_exp_lo
    fcmge   v5.4s, v0.4s, v4.4s          // mask = (x >= exp_lo)
    fmax    v0.4s, v0.4s, v4.4s
    VLDR    4, c_exp_hi
    fmin    v0.4s, v0.4s, v4.4s

    VLDR    4, c_log2e
    fmul    v1.4s, v0.4s, v4.4s
    frintn  v1.4s, v1.4s                 // k_f = round_nearest_even(x*log2e)
    fcvtzs  v2.4s, v1.4s                 // k_i

    VLDR    4, c_ln2_hi
    fmls    v0.4s, v1.4s, v4.4s          // r = x - k*ln2_hi
    VLDR    4, c_ln2_lo
    fmls    v0.4s, v1.4s, v4.4s          // r -= k*ln2_lo

    VLDR    3, c_exp_c6
    VLDR    4, c_exp_c5
    fmla    v4.4s, v3.4s, v0.4s          // v4 = c5 + c6*r
    VLDR    3, c_exp_c4
    fmla    v3.4s, v4.4s, v0.4s
    VLDR    4, c_exp_c3
    fmla    v4.4s, v3.4s, v0.4s
    VLDR    3, c_exp_c2
    fmla    v3.4s, v4.4s, v0.4s
    VLDR    4, c_one
    fmla    v4.4s, v3.4s, v0.4s
    VLDR    3, c_one
    fmla    v3.4s, v4.4s, v0.4s          // poly

    VLDR    4, c_127
    add     v2.4s, v2.4s, v4.4s
    shl     v2.4s, v2.4s, #23            // 2^k
    fmul    v0.4s, v3.4s, v2.4s
    and     v0.16b, v0.16b, v5.16b       // flush underflowed lanes to 0
    ret

// ---------------------------------------------------------------------------
// fast_expf_scalar: s0 = exp(s0)
// ---------------------------------------------------------------------------
fast_expf_scalar:
    stp     x30, xzr, [sp, #-16]!
    dup     v0.4s, v0.s[0]
    bl      fast_expf4
    ldp     x30, xzr, [sp], #16
    ret

// ---------------------------------------------------------------------------
// fast_sincos_f64: d0 = angle -> d0 = sin, d1 = cos. Clobbers x0, d0-d6, x9.
// ---------------------------------------------------------------------------
fast_sincos_f64:
    DLDR    2, dc_inv_pio2
    fmul    d1, d0, d2
    frintn  d1, d1                      // q_d
    fcvtzs  x0, d1                      // q
    DLDR    2, dc_pio2_hi
    fmsub   d0, d1, d2, d0               // x - q*pio2_hi
    DLDR    2, dc_pio2_lo
    fmsub   d0, d1, d2, d0               // r

    fmul    d2, d0, d0                  // r^2

    DLDR    3, dc_sin_s5
    DLDR    4, dc_sin_s4
    fmadd   d3, d3, d2, d4
    DLDR    4, dc_sin_s3
    fmadd   d3, d3, d2, d4
    DLDR    4, dc_sin_s2
    fmadd   d3, d3, d2, d4
    DLDR    4, dc_sin_s1
    fmadd   d3, d3, d2, d4
    DLDR    4, dc_one
    fmadd   d3, d3, d2, d4
    fmul    d3, d3, d0                  // sin_r

    DLDR    4, dc_cos_c5
    DLDR    5, dc_cos_c4
    fmadd   d4, d4, d2, d5
    DLDR    5, dc_cos_c3
    fmadd   d4, d4, d2, d5
    DLDR    5, dc_cos_c2
    fmadd   d4, d4, d2, d5
    DLDR    5, dc_cos_c1
    fmadd   d4, d4, d2, d5
    DLDR    5, dc_one
    fmadd   d4, d4, d2, d5              // cos_r

    and     w0, w0, #3
    cbz     w0, .Lsincos_q0
    cmp     w0, #1
    b.eq    .Lsincos_q1
    cmp     w0, #2
    b.eq    .Lsincos_q2
    // q == 3: sin = -cos_r, cos = sin_r
    fmov    d0, d4
    fneg    d0, d0
    fmov    d1, d3
    ret
.Lsincos_q0:
    fmov    d0, d3
    fmov    d1, d4
    ret
.Lsincos_q1:
    fmov    d0, d4
    fmov    d1, d3
    fneg    d1, d1
    ret
.Lsincos_q2:
    fmov    d0, d3
    fneg    d0, d0
    fmov    d1, d4
    fneg    d1, d1
    ret

// ---------------------------------------------------------------------------
// fast_sincosf: s0 -> s0 = sin, s1 = cos
// ---------------------------------------------------------------------------
fast_sincosf:
    stp     x30, xzr, [sp, #-16]!
    fcvt    d0, s0
    bl      fast_sincos_f64
    fcvt    s0, d0
    fcvt    s1, d1
    ldp     x30, xzr, [sp], #16
    ret

// ---------------------------------------------------------------------------
// log_f64: d0 = ln(d0), d0 > 0. Clobbers x0-x3, d0-d5, x9.
// ---------------------------------------------------------------------------
log_f64:
    fmov    x1, d0
    lsr     x2, x1, #52
    and     w2, w2, #0x7ff
    sub     w2, w2, #1023                // e
    movz    x3, #0xffff
    movk    x3, #0xffff, lsl #16
    movk    x3, #0xffff, lsl #32
    movk    x3, #0x000f, lsl #48         // mantissa mask = 0x000fffffffffffff
    and     x1, x1, x3
    movz    x3, #0x3ff0, lsl #48
    orr     x1, x1, x3
    fmov    d0, x1                      // m in [1,2)

    DLDR    1, dc_sqrt2
    fcmp    d0, d1
    b.lt    .Llog_reduced
    DLDR    1, dc_half
    fmul    d0, d0, d1
    add     w2, w2, #1
.Llog_reduced:
    DLDR    1, dc_one
    fsub    d2, d0, d1
    fadd    d3, d0, d1
    fdiv    d0, d2, d3                   // u = (m-1)/(m+1)
    fmul    d2, d0, d0                   // u^2

    DLDR    3, dc_inv13
    DLDR    4, dc_inv11
    fmadd   d3, d3, d2, d4
    DLDR    4, dc_inv9
    fmadd   d3, d3, d2, d4
    DLDR    4, dc_inv7
    fmadd   d3, d3, d2, d4
    DLDR    4, dc_inv5
    fmadd   d3, d3, d2, d4
    DLDR    4, dc_inv3
    fmadd   d3, d3, d2, d4
    DLDR    4, dc_one
    fmadd   d3, d3, d2, d4
    fmul    d3, d3, d0
    fadd    d3, d3, d3                   // ln(m)

    scvtf   d4, w2
    DLDR    5, dc_ln2_full
    fmadd   d0, d4, d5, d3               // + e*ln2
    ret

// ---------------------------------------------------------------------------
// exp_f64: d0 = exp(d0). Clobbers x0, d0-d5, x9.
// ---------------------------------------------------------------------------
exp_f64:
    DLDR    1, dc_log2e
    fmul    d1, d0, d1
    frintn  d1, d1
    fcvtzs  x0, d1
    DLDR    2, dc_ln2_hi
    fmsub   d0, d1, d2, d0
    DLDR    2, dc_ln2_lo
    fmsub   d0, d1, d2, d0               // r

    DLDR    3, dc_e10
    DLDR    4, dc_e9
    fmadd   d3, d3, d0, d4
    DLDR    4, dc_e8
    fmadd   d3, d3, d0, d4
    DLDR    4, dc_e7
    fmadd   d3, d3, d0, d4
    DLDR    4, dc_e6
    fmadd   d3, d3, d0, d4
    DLDR    4, dc_e5
    fmadd   d3, d3, d0, d4
    DLDR    4, dc_e4
    fmadd   d3, d3, d0, d4
    DLDR    4, dc_e3
    fmadd   d3, d3, d0, d4
    DLDR    4, dc_half
    fmadd   d3, d3, d0, d4
    DLDR    4, dc_one
    fmadd   d3, d3, d0, d4
    fmadd   d3, d3, d0, d4

    add     x0, x0, #1023
    lsl     x0, x0, #52
    fmov    d2, x0
    fmul    d0, d3, d2
    ret

// ---------------------------------------------------------------------------
// init_rope_freqs: x0 = out, x1 = head_dim, s0 = rope_theta
// inv_freq[i] = exp(-ln(theta) * 2i / head_dim), i in [0, head_dim/2)
// ---------------------------------------------------------------------------
init_rope_freqs:
    stp     x19, x20, [sp, #-64]!
    stp     x21, x30, [sp, #16]
    str     d8, [sp, #32]
    mov     x19, x0
    mov     x20, x1
    fcvt    d0, s0
    bl      log_f64
    scvtf   d1, x20
    fdiv    d0, d0, d1
    fneg    d8, d0                      // step = -ln(theta)/head_dim
    lsr     x20, x20, #1
    mov     x21, #0
1:  cmp     x21, x20
    b.hs    2f
    lsl     x2, x21, #1
    scvtf   d0, x2
    fmul    d0, d0, d8
    bl      exp_f64
    str     d0, [x19, x21, lsl #3]
    add     x21, x21, #1
    b       1b
2:  ldr     d8, [sp, #32]
    ldp     x21, x30, [sp, #16]
    ldp     x19, x20, [sp]
    add     sp, sp, #64
    ret

// ---------------------------------------------------------------------------
// compute_rope_cs: x0 = cos_out, x1 = sin_out, x2 = inv_freq,
//                  x3 = half_dim, x4 = pos
// ---------------------------------------------------------------------------
compute_rope_cs:
    stp     x19, x20, [sp, #-64]!
    stp     x21, x22, [sp, #16]
    stp     x23, x30, [sp, #32]
    str     d8, [sp, #48]
    mov     x19, x0
    mov     x20, x1
    mov     x21, x2
    mov     x22, x3
    scvtf   d8, x4
    mov     x23, #0
1:  cmp     x23, x22
    b.hs    2f
    ldr     d0, [x21, x23, lsl #3]
    fmul    d0, d0, d8                  // angle = pos * inv_freq[i]
    bl      fast_sincos_f64
    fcvt    s1, d1
    fcvt    s0, d0
    str     s0, [x19, x23, lsl #2]
    str     s1, [x20, x23, lsl #2]
    add     x23, x23, #1
    b       1b
2:  ldr     d8, [sp, #48]
    ldp     x23, x30, [sp, #32]
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp]
    add     sp, sp, #64
    ret

// ---------------------------------------------------------------------------
// rope_apply: x0 = vec, x1 = cos, x2 = sin, x3 = n_heads, x4 = head_dim
// split-half NeoX rotation, per head.
// ---------------------------------------------------------------------------
rope_apply:
    lsr     x5, x4, #1                   // half
    mov     x6, #0                      // h
1:  cmp     x6, x3
    b.hs    9f
    mul     x7, x6, x4
    add     x7, x0, x7, lsl #2           // head base
    mov     x8, #0                      // i
2:  cmp     x8, x5
    b.hs    8f
    ldr     s0, [x7, x8, lsl #2]         // x0
    add     x10, x8, x5
    ldr     s1, [x7, x10, lsl #2]        // x1
    ldr     s2, [x1, x8, lsl #2]         // cos
    ldr     s3, [x2, x8, lsl #2]         // sin
    fmul    s4, s0, s2
    fnmsub  s4, s1, s3, s4               // x0*c - x1*s
    fmul    s5, s0, s3
    fmadd   s5, s1, s2, s5               // x0*s + x1*c
    str     s4, [x7, x8, lsl #2]
    str     s5, [x7, x10, lsl #2]
    add     x8, x8, #1
    b       2b
8:  add     x6, x6, #1
    b       1b
9:  ret

// ---------------------------------------------------------------------------
// rmsnorm: x0 = out, x1 = x, x2 = w, x3 = n, s0 = eps. n multiple of 4.
// ---------------------------------------------------------------------------
rmsnorm:
    stp     x19, x30, [sp, #-16]!
    mov     x19, x3                     // save n
    movi    v1.16b, #0
    mov     x4, #0
Lrm1: cmp     x4, x3, lsl #2
    b.hs    Lrm2
    ldr     q0, [x1, x4]
    fmla    v1.4s, v0.4s, v0.4s
    add     x4, x4, #16
    b       Lrm1
Lrm2: faddp   v1.4s, v1.4s, v1.4s          // [a+c, b+d, ...]
    faddp   v1.4s, v1.4s, v1.4s          // lane0 = (a+c)+(b+d)
    umov    w5, v1.s[0]
    fmov    s5, w5
    scvtf   s3, x19
    fdiv    s5, s5, s3                  // mean
    fadd    s5, s5, s0                  // + eps
    fsqrt   s5, s5
    VLDR    4, c_one
    fdiv    s5, s4, s5                  // 1/sqrt(mean+eps)
    dup     v1.4s, v5.s[0]
    mov     x4, #0
Lrm3: cmp     x4, x3, lsl #2
    b.hs    Lrm4
    ldr     q0, [x1, x4]
    ldr     q2, [x2, x4]
    fmul    v0.4s, v0.4s, v1.4s
    fmul    v0.4s, v0.4s, v2.4s
    str     q0, [x0, x4]
    add     x4, x4, #16
    b       Lrm3
Lrm4: ldp     x19, x30, [sp], #16
    ret

// ---------------------------------------------------------------------------
// softmax: x0 = x, x1 = n (in place). Clobbers v0-v9, x2-x4, x9.
// ---------------------------------------------------------------------------
softmax:
    stp     x30, xzr, [sp, #-16]!
    cbz     x1, .Lsm_done
    ldr     s8, [x0]                     // max
    mov     x2, #1
1:  cmp     x2, x1
    b.hs    2f
    ldr     s1, [x0, x2, lsl #2]
    fmax    s8, s8, s1
    add     x2, x2, #1
    b       1b
2:  movi    v9.16b, #0                   // sum
    mov     x2, #0
3:  cmp     x2, x1
    b.hs    4f
    ldr     s0, [x0, x2, lsl #2]
    fsub    s0, s0, s8
    bl      fast_expf_scalar            // clobbers v0-v5
    fadd    s9, s9, s0
    str     s0, [x0, x2, lsl #2]
    add     x2, x2, #1
    b       3b
4:  VLDR    2, c_one
    fdiv    s9, s2, s9                   // 1/sum
    dup     v9.4s, v9.s[0]
    mov     x2, #0
5:  add     x3, x2, #4
    cmp     x3, x1
    b.gt    6f
    ldr     q0, [x0, x2, lsl #4]
    fmul    v0.4s, v0.4s, v9.4s
    str     q0, [x0, x2, lsl #4]
    add     x2, x2, #4
    b       5b
6:  cmp     x2, x1
    b.hs    .Lsm_done
    ldr     s0, [x0, x2, lsl #2]
    fmul    s0, s0, s9
    str     s0, [x0, x2, lsl #2]
    add     x2, x2, #1
    b       6b
.Lsm_done:
    ldp     x30, xzr, [sp], #16
    ret

// ---------------------------------------------------------------------------
// silu_mul: x0 = gate_inout, x1 = up, x2 = n (multiple of 4).
// gate = gate * sigmoid(gate) * up
// ---------------------------------------------------------------------------
silu_mul:
    stp     x30, xzr, [sp, #-16]!
    mov     x3, #0
1:  cmp     x3, x2, lsl #2
    b.hs    2f
    ldr     q7, [x0, x3]                 // g
    fneg    v0.4s, v7.4s
    bl      fast_expf4                  // v0 = exp(-g)
    VLDR    6, c_one                     // reload: fast_expf4 clobbers v0-v5 + s31
    fadd    v0.4s, v0.4s, v6.4s
    fdiv    v0.4s, v6.4s, v0.4s          // sigmoid(g)
    fmul    v0.4s, v0.4s, v7.4s
    ldr     q1, [x1, x3]
    fmul    v0.4s, v0.4s, v1.4s
    str     q0, [x0, x3]
    add     x3, x3, #16
    b       1b
2:  ldp     x30, xzr, [sp], #16
    ret

// ---------------------------------------------------------------------------
// vec_add: x0 = dst, x1 = src, x2 = n
// ---------------------------------------------------------------------------
vec_add:
1:  cmp     x2, #4
    b.lo    2f
    ldr     q0, [x1], #16
    ldr     q1, [x0]
    fadd    v1.4s, v1.4s, v0.4s
    str     q1, [x0], #16
    sub     x2, x2, #4
    b       1b
2:  cbz     x2, 3f
    ldr     s0, [x1], #4
    ldr     s1, [x0]
    fadd    s1, s1, s0
    str     s1, [x0], #4
    sub     x2, x2, #1
    b       2b
3:  ret

// ---------------------------------------------------------------------------
// argmax_f32: x0 = x, x1 = n -> x0 = index (strict >, first index wins ties)
// ---------------------------------------------------------------------------
argmax_f32:
    cbz     x1, .Lam_zero
    ldr     s0, [x0]                     // best val
    mov     x3, #0                      // best idx
    mov     x2, #1
1:  cmp     x2, x1
    b.hs    2f
    ldr     s1, [x0, x2, lsl #2]
    fcmp    s1, s0
    b.le    3f
    fmov    s0, s1
    mov     x3, x2
3:  add     x2, x2, #1
    b       1b
2:  mov     x0, x3
    ret
.Lam_zero:
    mov     x0, #0
    ret

// ---------------------------------------------------------------------------
// sample_top_p: x0 = logits, x1 = probs, x2 = vocab, s0 = temp,
//               s1 = topp, x3 = &rng_state -> x0 = token
// ---------------------------------------------------------------------------
sample_top_p:
    stp     x19, x20, [sp, #-96]!
    stp     x21, x22, [sp, #16]
    stp     x23, x24, [sp, #32]
    stp     x25, x30, [sp, #48]
    str     d8, [sp, #64]
    str     d9, [sp, #72]
    mov     x19, x0
    mov     x20, x1
    mov     x21, x2
    mov     x22, x3
    fmov    s8, s0                      // temp
    fmov    s9, s1                      // topp

    // inv_temp
    VLDR    1, c_one
    fdiv    s1, s1, s8
    dup     v1.4s, v1.s[0]
    mov     x23, #0
1:  add     x24, x23, #4
    cmp     x24, x21
    b.gt    2f
    ldr     q0, [x19, x23, lsl #4]
    fmul    v0.4s, v0.4s, v1.4s
    str     q0, [x20, x23, lsl #4]
    add     x23, x23, #4
    b       1b
2:  cmp     x23, x21
    b.hs    3f
    ldr     s0, [x19, x23, lsl #2]
    fmul    s0, s0, s1
    str     s0, [x20, x23, lsl #2]
    add     x23, x23, #1
    b       2b
3:  mov     x0, x20
    mov     x1, x21
    bl      softmax

    // xorshift64* -> u in [0,1)
    ldr     x0, [x22]
    lsr     x1, x0, #12
    eor     x0, x0, x1
    lsl     x1, x0, #25
    eor     x0, x0, x1
    lsr     x1, x0, #27
    eor     x0, x0, x1
    str     x0, [x22]
    movz    x1, #0xf491
    movk    x1, #0x4f6c, lsl #16
    movk    x1, #0xdd1d, lsl #32
    movk    x1, #0x2545, lsl #48
    mul     x0, x0, x1
    lsr     x0, x0, #40
    ucvtf   s0, x0
    VLDR    1, c_inv_2p24
    fmul    s0, s0, s1                  // u

    // top-p setup
    VLDR    2, c_one
    fsub    s2, s2, s9                  // 1 - topp
    VLDR    3, c_tiny
    fcmp    s2, s3
    b.le    .Lstp_full

    // threshold = max_p * (1 - topp)
    ldr     s3, [x20]
    mov     x23, #1
4:  cmp     x23, x21
    b.hs    5f
    ldr     s4, [x20, x23, lsl #2]
    fmax    s3, s3, s4
    add     x23, x23, #1
    b       4b
5:  fmul    s3, s3, s2

    // kept_sum
    movi    v5.16b, #0
    mov     x23, #0
6:  cmp     x23, x21
    b.hs    7f
    ldr     s4, [x20, x23, lsl #2]
    fcmp    s4, s3
    b.lt    8f
    fadd    s5, s5, s4
8:  add     x23, x23, #1
    b       6b
7:  fmul    s0, s0, s5                  // target

    // filtered CDF
    movi    v5.16b, #0
    mov     x23, #0
    mov     x24, #0
9:  cmp     x23, x21
    b.hs    12f
    ldr     s4, [x20, x23, lsl #2]
    fcmp    s4, s3
    b.lt    11f
    mov     x24, x23
    fadd    s5, s5, s4
    fcmp    s5, s0
    b.ge    13f
11: add     x23, x23, #1
    b       9b
12: mov     x23, x24
    b       13f

.Lstp_full:
    movi    v5.16b, #0
    mov     x23, #0
14: cmp     x23, x21
    b.hs    15f
    ldr     s4, [x20, x23, lsl #2]
    fadd    s5, s5, s4
    fcmp    s5, s0
    b.ge    13f
    add     x23, x23, #1
    b       14b
15: sub     x23, x21, #1

13: mov     x0, x23
    ldr     d8, [sp, #64]
    ldr     d9, [sp, #72]
    ldp     x25, x30, [sp, #48]
    ldp     x23, x24, [sp, #32]
    ldp     x21, x22, [sp, #16]
    ldp     x19, x20, [sp]
    add     sp, sp, #96
    ret

// ---------------------------------------------------------------------------
// constants (kept in .text: our ELF packer emits one loadable segment)
// ---------------------------------------------------------------------------
    .balign 8
c_one:        .float 1.0
c_exp_hi:     .float 88.3762626647949
c_exp_lo:     .float -87.3365447504000
c_log2e:      .float 1.4426950408889634
c_ln2_hi:     .float 0.693359375
c_ln2_lo:     .float -0.000212194440
c_exp_c2:     .float 0.5
c_exp_c3:     .float 0.1666666716337204
c_exp_c4:     .float 0.0416666679084301
c_exp_c5:     .float 0.008333333767950535
c_exp_c6:     .float 0.0013888889225199819
c_inv_2p24:   .float 5.960464477539063e-8
c_tiny:       .float 1.0e-5
c_127:        .word 127

    .balign 8
dc_one:       .double 1.0
dc_half:      .double 0.5
dc_sqrt2:     .double 1.4142135623730951
dc_ln2_full:  .double 0.69314718055994530942
dc_log2e:     .double 1.44269504088896340736
dc_ln2_hi:    .double 0.69314718055994530942
dc_ln2_lo:    .double 0.0
dc_inv_pio2:  .double 0.63661977236758134308
dc_pio2_hi:   .quad 0x3FF921FB54400000
dc_pio2_lo:   .quad 0x3DD0B4611A626331
dc_sign_mask: .quad 0x8000000000000000
dc_sin_s1:    .double -0.16666666666666666667
dc_sin_s2:    .double 0.00833333333333333333
dc_sin_s3:    .double -0.00019841269841269841
dc_sin_s4:    .double 0.00000275573192239859
dc_sin_s5:    .double -0.00000002505210838544
dc_cos_c1:    .double -0.5
dc_cos_c2:    .double 0.04166666666666666667
dc_cos_c3:    .double -0.00138888888888888889
dc_cos_c4:    .double 0.00002480158730158730
dc_cos_c5:    .double -0.00000027557319223986
dc_inv3:      .double 0.33333333333333333333
dc_inv5:      .double 0.2
dc_inv7:      .double 0.14285714285714285714
dc_inv9:      .double 0.11111111111111111111
dc_inv11:     .double 0.09090909090909090909
dc_inv13:     .double 0.07692307692307692308
dc_e3:        .double 0.16666666666666666667
dc_e4:        .double 0.04166666666666666667
dc_e5:        .double 0.00833333333333333333
dc_e6:        .double 0.00138888888888888889
dc_e7:        .double 0.00019841269841269841
dc_e8:        .double 0.00002480158730158730
dc_e9:        .double 0.00000275573192239859
dc_e10:       .double 0.00000027557319223986
