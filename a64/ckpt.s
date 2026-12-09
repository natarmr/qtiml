// ckpt.s - bisect the membw segfault: exit code = last completed stage
    .text
    .global _start
_start:
    sub     sp, sp, #512
    // stage 1: mmap 4 MiB
    mov     x0, #0
    mov     x1, #4
    lsl     x1, x1, #20
    mov     x2, #3
    mov     x3, #0x22
    mov     x4, #-1
    mov     x5, #0
    mov     x8, #222
    svc     #0
    mov     x23, x0
    mov     x0, #0
    mov     x8, #93             // exit 0 if we got here but mmap failed
    cmp     x23, #0
    b.mi    9f
    // stage 2: fill
    movi    v0.16b, #0x5a
    mov     x9, x23
    add     x10, x23, #4
    lsl     x10, x10, #20
1:  stp     q0, q0, [x9], #32
    stp     q0, q0, [x9], #32
    cmp     x9, x10
    b.lo    1b
    // stage 3: read
    movi    v0.16b, #0
    mov     x9, x23
2:  ldp     q4, q5, [x9], #32
    eor     v0.16b, v0.16b, v4.16b
    cmp     x9, x10
    b.lo    2b
    // stage 4: clock_gettime
    mov     x0, #1
    mov     x1, sp
    mov     x8, #113
    svc     #0
    // stage 5: print
    mov     x0, #1
    adr     x1, msg
    mov     x2, #3
    mov     x8, #64
    svc     #0
    mov     x0, #5
    b       9f
msg:    .ascii "OK\n"
    .balign 4
9:  mov     x8, #93
    svc     #0
