// trace.s - print a marker after each stage; last marker = crash point
    .text
    .global _start
_start:
    adr     x19, marks
    mov     x20, #0
    // stage 0: stack
    sub     sp, sp, #512
    movz    x9, #0x4141, lsl #16
    movk    x9, #0x4141
    str     x9, [sp]
    bl      mark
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
    bl      mark
    // stage 2: fill
    movi    v0.16b, #0x5a
    mov     x9, x23
    mov     x10, #4
    lsl     x10, x10, #20
    add     x10, x23, x10
1:  stp     q0, q0, [x9], #32
    stp     q0, q0, [x9], #32
    cmp     x9, x10
    b.lo    1b
    bl      mark
    // stage 3: read
    movi    v0.16b, #0
    mov     x9, x23
2:  ldp     q4, q5, [x9], #32
    eor     v0.16b, v0.16b, v4.16b
    cmp     x9, x10
    b.lo    2b
    bl      mark
    // stage 4: clock_gettime
    mov     x0, #1
    mov     x1, sp
    mov     x8, #113
    svc     #0
    bl      mark
    mov     x0, #0
    mov     x8, #93
    svc     #0

mark:   // write marks[x20], x20++
    ldrb    w2, [x19, x20]
    cbz     w2, 1f
    mov     x0, #1
    add     x1, x19, x20
    mov     x2, #1
    mov     x8, #64
    svc     #0
    add     x20, x20, #1
1:  ret
marks:  .ascii "012345"
    .balign 4
