#!/usr/bin/env bash
# test_math_a64.sh - build and run isolated kernel tests under qemu, comparing
# raw binary output with NumPy via scripts/test_math_a64.py-style checks.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
B=build/_mathtest
cat > $B.s <<'EOF'
    .include "/home/zirmythen/Code/unoqML/a64/src/math.s"
    .text
    .global _start
_start:
    sub     sp, sp, #704
    // expf 16 values
    adr     x10, exp_in
    mov     x21, #0
Lexp: ldr     q0, [x10, x21]
    bl      fast_expf4
    str     q0, [sp, x21]
    add     x21, x21, #16
    cmp     x21, #64
    b.lo    Lexp
    // sincos 8 doubles -> sin[8] then cos[8]
    adr     x10, sc_in
    mov     x21, #0
Lsc: ldr     d0, [x10, x21, lsl #3]
    bl      fast_sincos_f64
    add     x7, sp, #64
    add     x7, x7, x21, lsl #4
    str     d0, [x7]
    add     x7, sp, #192
    add     x7, x7, x21, lsl #4
    str     d1, [x7]
    add     x21, x21, #1
    cmp     x21, #8
    b.lo    Lsc
    // log/exp 4 doubles each
    adr     x10, lg_in
    mov     x21, #0
Llg: ldr     d0, [x10, x21, lsl #3]
    bl      log_f64
    add     x7, sp, x21, lsl #3
    str     d0, [x7, #320]
    ldr     d0, [x10, x21, lsl #3]
    bl      exp_f64
    add     x7, sp, x21, lsl #3
    str     d0, [x7, #384]
    add     x21, x21, #1
    cmp     x21, #4
    b.lo    Llg
    // rmsnorm 16 + silu 4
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
    ldr     q0, [x1]
    str     q0, [sp, #448]
    ldr     q0, [x1, #16]
    str     q0, [sp, #464]
    adr     x1, silu_g
    ldr     q0, [x1]
    str     q0, [sp, #480]
    // softmax 8 + rope 8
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
    str     q0, [sp, #496]
    ldr     q0, [x1, #16]
    str     q0, [sp, #512]
    adr     x1, rope_vec
    ldr     q0, [x1]
    str     q0, [sp, #528]
    ldr     q0, [x1, #16]
    str     q0, [sp, #544]
    // argmax 3
    adr     x0, am_x1
    mov     x1, #5
    bl      argmax_f32
    str     x0, [sp, #576]
    adr     x0, am_x2
    mov     x1, #5
    bl      argmax_f32
    str     x0, [sp, #584]
    adr     x0, am_x3
    mov     x1, #5
    bl      argmax_f32
    str     x0, [sp, #592]
    mov     x0, #1
    mov     x1, sp
    mov     x2, #600
    mov     x8, #64
    svc     #0
    mov     x0, #0
    mov     x8, #93
    svc     #0

    .balign 8
exp_in: .float 0,1,-1,0.5,-0.5,2,-2,10,-10,88,-87,0.001,-0.001,5.5,-5.5,20
sc_in: .double 0,1,-1,3.141592653589793,0.5,100,-12345.678,1e6
lg_in: .double 1,2,0.5,10
rms_x: .float 0.5,-1.5,2.5,-3.5,4.5,-5.5,6.5,-7.5,8.5,-9.5,10.5,-11.5,12.5,-13.5,14.5,-15.5
rms_w: .float 1,0.9,0.8,0.7,0.6,0.5,0.4,0.3,0.2,0.1,0.05,0.15,0.25,0.35,0.45,0.55
c_eps: .float 0.000001
silu_g: .float -3,-0.5,0.5,3
silu_u: .float 1,2,3,4
sm_x: .float 1,2,3,4,3,2,1,0
rope_vec: .float 1,2,3,4,5,6,7,8
rope_cos: .float 0.9,0.8
rope_sin: .float 0.1,0.2
am_x1: .float 1,3,2,0.5,-1
am_x2: .float -2,-1,-3,-0.5,-4
am_x3: .float 1,1,1,1,1
rms_out: .space 64
EOF
tools/a64build.sh $B.s build/test_math_a64.elf 0 --rwx
qemu-aarch64-static build/test_math_a64.elf > build/test_math_a64.bin
python3 scripts/test_math_a64.py build/test_math_a64.bin
