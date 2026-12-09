// test_math_bin.s - dump raw binary results of the AArch64 math kernels to
// stdout. Python counterpart: scripts/test_math_a64.py
// build: tools/a64build.sh a64/tests/test_math_bin.s build/test_math_bin.elf 0 --rwx

    .include "/home/zirmythen/Code/unoqML/a64/src/math.s"

    .text
    .global _start
_start:
    sub     sp, sp, #1024

    // ---- block 1: 16 expf results (64 bytes) ----
    adr     x10, exp_in
    mov     x21, #0
Lexp: ldr     q0, [x10, x21]
    bl      fast_expf4
    str     q0, [sp, x21]
    add     x21, x21, #16
    cmp     x21, #64
    b.lo    Lexp
    mov     x0, #1
    mov     x1, sp
    mov     x2, #64
    mov     x8, #64
    svc     #0

    // ---- block 2: 8 sin + 8 cos doubles (128 bytes) ----
    adr     x10, sc_in
    mov     x21, #0
Lsc: ldr     d0, [x10, x21, lsl #3]
    bl      fast_sincos_f64
    add     x7, sp, x21, lsl #4
    str     d0, [x7]                        // sin[i] at [i*16]
    add     x7, sp, x21, lsl #4
    str     d1, [x7, #128]                  // cos[i] at [i*16+128]
    add     x21, x21, #1
    cmp     x21, #8
    b.lo    Lsc
    mov     x0, #1
    mov     x1, sp
    mov     x2, #128
    mov     x8, #64
    svc     #0

    // ---- block 3: 4 log + 4 exp doubles (64 bytes) ----
    adr     x10, log_in
    mov     x21, #0
Llg: ldr     d0, [x10, x21, lsl #3]
    bl      log_f64
    add     x7, sp, x21, lsl #3
    str     d0, [x7]
    add     x21, x21, #8
    cmp     x21, #32
    b.lo    Llg
    mov     x21, #0
Lex64: ldr     d0, [x10, x21, lsl #3]
    bl      exp_f64
    add     x7, sp, x21, lsl #3
    str     d0, [x7, #32]
    add     x21, x21, #8
    cmp     x21, #32
    b.lo    Lex64
    mov     x0, #1
    mov     x1, sp
    mov     x2, #64
    mov     x8, #64
    svc     #0

    // ---- block 4: rmsnorm 16 floats (64 B) + silu_mul 4 floats (16 B) ----
    adr     x0, rms_out
    adr     x1, rms_x
    adr     x2, rms_w
    mov     x3, #16
    adr     x9, c_eps
    ldr     s0, [x9]
    bl      rmsnorm
    adr     x0, silu_g
    adr     x1, silu_u
    mov     x2, #4
    bl      silu_mul
    adr     x1, rms_out
    mov     x21, #0
Lcp1: ldr     q0, [x1, x21]
    str     q0, [sp, x21]
    add     x21, x21, #16
    cmp     x21, #64
    b.lo    Lcp1
    adr     x1, silu_g
    ldr     q0, [x1]
    str     q0, [sp, #64]
    mov     x0, #1
    mov     x1, sp
    mov     x2, #80
    mov     x8, #64
    svc     #0

    // ---- block 5: softmax 8 floats (32 B) + rope_apply 8 floats (32 B) ----
    adr     x0, sm_x
    mov     x1, #8
    bl      softmax
    adr     x0, rope_vec
    adr     x1, rope_cos
    adr     x2, rope_sin
    mov     x3, #2
    mov     x4, #4
    bl      rope_apply
    adr     x1, sm_x
    ldr     q0, [x1]
    str     q0, [sp]
    adr     x1, rope_vec
    ldr     q0, [x1]
    str     q0, [sp, #32]
    mov     x0, #1
    mov     x1, sp
    mov     x2, #64
    mov     x8, #64
    svc     #0

    // ---- block 6: 3 argmax results as u64 (24 B) ----
    adr     x0, am_x1
    mov     x1, #5
    bl      argmax_f32
    str     x0, [sp]
    adr     x0, am_x2
    mov     x1, #5
    bl      argmax_f32
    str     x0, [sp, #8]
    adr     x0, am_x3
    mov     x1, #5
    bl      argmax_f32
    str     x0, [sp, #16]
    mov     x0, #1
    mov     x1, sp
    mov     x2, #24
    mov     x8, #64
    svc     #0

    mov     x0, #0
    mov     x8, #93
    svc     #0

    .balign 8
exp_in:   .float 0.0, 1.0, -1.0, 0.5, -0.5, 2.0, -2.0, 10.0, -10.0, 88.0, -87.0, 0.001, -0.001, 5.5, -5.5, 20.0
sc_in:    .double 0.0, 1.0, -1.0, 3.141592653589793, 0.5, 100.0, -12345.678, 1000000.0
log_in:   .double 1.0, 2.0, 0.5, 10.0
rms_x:    .float 0.5, -1.5, 2.5, -3.5, 4.5, -5.5, 6.5, -7.5, 8.5, -9.5, 10.5, -11.5, 12.5, -13.5, 14.5, -15.5
rms_w:    .float 1.0, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3, 0.2, 0.1, 0.05, 0.15, 0.25, 0.35, 0.45, 0.55
c_eps:    .float 0.000001
silu_g:   .float -3.0, -0.5, 0.5, 3.0
silu_u:   .float 1.0, 2.0, 3.0, 4.0
sm_x:     .float 1.0, 2.0, 3.0, 4.0, 3.0, 2.0, 1.0, 0.0
rope_vec: .float 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0
rope_cos: .float 0.9, 0.8
rope_sin: .float 0.1, 0.2
am_x1:    .float 1.0, 3.0, 2.0, 0.5, -1.0
am_x2:    .float -2.0, -1.0, -3.0, -0.5, -4.0
am_x3:    .float 1.0, 1.0, 1.0, 1.0, 1.0
rms_out:  .space 64
