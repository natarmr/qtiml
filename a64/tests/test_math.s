// test_math.s - exercise the AArch64 math kernels and print hex results for
// scripts/test_math_a64.py to compare against NumPy.
// build: tools/a64build.sh a64/tests/test_math.s build/test_math.elf
// run:   qemu-aarch64-static build/test_math.elf > out.txt

    .include "/home/zirmythen/Code/unoqML/a64/src/math.s"

    .text
    .global _start

_start:
    // ---------------- exp: 16 floats -> 16 lines ----------------
    adr     x10, exp_in
    mov     x21, #0
1:  ldr     q0, [x10, x21]
    bl      fast_expf4
    adr     x11, tag_exp
    bl      print_tag
    bl      print4
    add     x21, x21, #16
    cmp     x21, #64
    b.lo    1b

    // ---------------- sincos f64: 8 doubles ----------------
    adr     x10, sc_in
    mov     x21, #0
2:  ldr     d0, [x10, x21, lsl #3]
    bl      fast_sincos_f64
    str     d0, [sp, #-16]!          // keep results across the print call
    str     d1, [sp, #8]
    adr     x11, tag_sin
    bl      print_tag
    ldr     d0, [sp]
    bl      print_hex64
    adr     x11, tag_cos
    bl      print_tag
    ldr     d0, [sp, #8]
    bl      print_hex64
    add     sp, sp, #16
    add     x21, x21, #1
    cmp     x21, #8
    b.lo    2b

    // ---------------- log f64: 4 doubles ----------------
    adr     x10, log_in
    mov     x21, #0
3:  ldr     d0, [x10, x21, lsl #3]
    bl      log_f64
    adr     x11, tag_log
    bl      print_tag
    bl      print_hex64
    add     x21, x21, #1
    cmp     x21, #4
    b.lo    3b

    // ---------------- exp f64: 4 doubles ----------------
    adr     x10, log_in
    mov     x21, #0
4:  ldr     d0, [x10, x21, lsl #3]
    bl      exp_f64
    adr     x11, tag_exp64
    bl      print_tag
    bl      print_hex64
    add     x21, x21, #1
    cmp     x21, #4
    b.lo    4b

    // ---------------- rmsnorm: n=16 ----------------
    adr     x0, rms_out
    adr     x1, rms_x
    adr     x2, rms_w
    mov     x3, #16
    adr     x9, c_eps
    ldr     s0, [x9]
    bl      rmsnorm
    adr     x10, rms_out
    mov     x21, #0
5:  adr     x11, tag_rms
    bl      print_tag
    ldr     s0, [x10, x21, lsl #2]
    fmov    w0, s0
    bl      print_hex32
    add     x21, x21, #1
    cmp     x21, #16
    b.lo    5b

    // ---------------- silu_mul: n=4 ----------------
    adr     x0, silu_g
    adr     x1, silu_u
    mov     x2, #4
    bl      silu_mul
    adr     x10, silu_g
    mov     x21, #0
6:  adr     x11, tag_silu
    bl      print_tag
    ldr     s0, [x10, x21, lsl #2]
    fmov    w0, s0
    bl      print_hex32
    add     x21, x21, #1
    cmp     x21, #4
    b.lo    6b

    // ---------------- softmax: n=8 ----------------
    adr     x0, sm_x
    mov     x1, #8
    bl      softmax
    adr     x10, sm_x
    mov     x21, #0
7:  adr     x11, tag_sm
    bl      print_tag
    ldr     s0, [x10, x21, lsl #2]
    fmov    w0, s0
    bl      print_hex32
    add     x21, x21, #1
    cmp     x21, #8
    b.lo    7b

    // ---------------- rope_apply: 2 heads x 4 dims ----------------
    adr     x0, rope_vec
    adr     x1, rope_cos
    adr     x2, rope_sin
    mov     x3, #2
    mov     x4, #4
    bl      rope_apply
    adr     x10, rope_vec
    mov     x21, #0
8:  adr     x11, tag_rope
    bl      print_tag
    ldr     s0, [x10, x21, lsl #2]
    fmov    w0, s0
    bl      print_hex32
    add     x21, x21, #1
    cmp     x21, #8
    b.lo    8b

    // ---------------- argmax: 3 cases ----------------
    adr     x0, am_x1
    mov     x1, #5
    bl      argmax_f32
    adr     x11, tag_amax
    bl      print_tag
    bl      print_dec
    adr     x0, am_x2
    mov     x1, #5
    bl      argmax_f32
    adr     x11, tag_amax
    bl      print_tag
    bl      print_dec
    adr     x0, am_x3
    mov     x1, #5
    bl      argmax_f32
    adr     x11, tag_amax
    bl      print_tag
    bl      print_dec

    mov     x0, #0
    mov     x8, #93
    svc     #0

// ---------------------------------------------------------------------------
// output helpers
// ---------------------------------------------------------------------------
// print_tag: x11 = pointer to "TAG " (4 chars)
print_tag:
    mov     x0, #1
    mov     x1, x11
    mov     x2, #4
    mov     x8, #64
    svc     #0
    ret

// print4: v0 = 4 floats -> 4 hex lines. Inlined, no bl.
print4:
    sub     sp, sp, #48
    str     q0, [sp]                // source floats
    mov     x16, #0
Lp4: ldr     w0, [sp, x16]
    adr     x2, hexdigits
    mov     w4, w0
    mov     x1, #0
Li4: lsr     w3, w4, #28
    ldrb    w5, [x2, x3]
    add     x6, sp, #16
    strb    w5, [x6, x1]
    lsl     w4, w4, #4
    add     x1, x1, #1
    cmp     x1, #8
    b.lo    Li4
    mov     w5, #'\n'
    add     x6, sp, #16
    strb    w5, [x6, #8]
    mov     x0, #1
    add     x1, sp, #16
    mov     x2, #9
    mov     x8, #64
    svc     #0
    add     x16, x16, #4
    cmp     x16, #16
    b.lo    Lp4
    add     sp, sp, #48
    ret

// print_hex32: w0 -> "xxxxxxxx\n"
print_hex32:
    sub     sp, sp, #16
    adr     x2, hexdigits
    mov     w4, w0
    mov     x1, #0
1:  lsr     w3, w4, #28
    ldrb    w5, [x2, x3]
    strb    w5, [sp, x1]
    lsl     w4, w4, #4
    add     x1, x1, #1
    cmp     x1, #8
    b.lo    1b
    mov     w5, #'\n'
    strb    w5, [sp, #8]
    mov     x0, #1
    mov     x1, sp
    mov     x2, #9
    mov     x8, #64
    svc     #0
    add     sp, sp, #16
    ret

// print_hex64: d0 -> "xxxxxxxxxxxxxxxx\n"
print_hex64:
    sub     sp, sp, #24
    fmov    x4, d0
    adr     x2, hexdigits
    mov     x1, #0
1:  lsr     x3, x4, #60
    ldrb    w5, [x2, x3]
    strb    w5, [sp, x1]
    lsl     x4, x4, #4
    add     x1, x1, #1
    cmp     x1, #16
    b.lo    1b
    mov     w5, #'\n'
    strb    w5, [sp, #16]
    mov     x0, #1
    mov     x1, sp
    mov     x2, #17
    mov     x8, #64
    svc     #0
    add     sp, sp, #24
    ret

// print_dec: x0 = u64 -> decimal + newline
print_dec:
    sub     sp, sp, #32
    add     x1, sp, #24
    mov     x2, #10
    mov     x3, x0
1:  udiv    x4, x3, x2
    msub    x5, x4, x2, x3
    add     w5, w5, #'0'
    sub     x1, x1, #1
    strb    w5, [x1]
    mov     x3, x4
    cbnz    x3, 1b
    sub     x1, x1, #1
    mov     w5, #'\n'
    strb    w5, [x1]
    mov     x0, #1
    mov     x2, sp
    add     x2, x2, #24
    sub     x2, x2, x1
    mov     x8, #64
    svc     #0
    add     sp, sp, #32
    ret

// ---------------------------------------------------------------------------
// test data
// ---------------------------------------------------------------------------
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
tag_cnt:   .ascii "CNT "
tag_exp:   .ascii "EXP "
tag_sin:   .ascii "SIN "
tag_cos:   .ascii "COS "
tag_log:   .ascii "LOG "
tag_exp64: .ascii "E64 "
tag_rms:   .ascii "RMS "
tag_silu:  .ascii "SILU"
tag_sm:    .ascii "SMAX"
tag_rope:  .ascii "ROPE"
tag_amax:  .ascii "AMAX"
hexdigits: .ascii "0123456789abcdef"
