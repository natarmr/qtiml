// membw.s - streaming-read memory bandwidth probe (freestanding AArch64)
//
// usage: membw <total_MiB> <index> <count>
//   Each of <count> processes maps total/count MiB, fills it, then times a
//   sequential 128-bit read pass over its own region.
//   Prints one line: "<index> <ns> <checksum>"
//
// build: tools/a64build.sh a64/membw.s build/membw.elf

    .text
    .global _start

// --- tiny helpers ---------------------------------------------------------
// atoi: x0 = ptr, returns x0 = value, x1 = end ptr
atoi:
    mov     x2, x0
    mov     x0, #0
1:  ldrb    w3, [x2]
    sub     w3, w3, #'0'
    cmp     w3, #9
    b.hi    2f
    mov     x4, #10
    madd    x0, x0, x4, x3
    add     x2, x2, #1
    b       1b
2:  ret

// print_u64: x0 = value, x1 = buffer end (writes backwards), returns x1 = start
print_u64:
    mov     x2, #10
1:  udiv    x3, x0, x2
    msub    x4, x3, x2, x0       // digit = value - quot*10
    add     w4, w4, #'0'
    sub     x1, x1, #1
    strb    w4, [x1]
    mov     x0, x3
    cbnz    x0, 1b
    ret

// mark: emit marks[x20], x20++ (progress trace)
mark:
    adr     x6, marks
    ldrb    w2, [x6, x20]
    cbz     w2, 1f
    mov     x0, #1
    add     x1, x6, x20
    mov     x2, #1
    mov     x8, #64
    svc     #0
    add     x20, x20, #1
1:  ret
marks:  .ascii "ABCDEFGH"
    .balign 4

// --- entry ----------------------------------------------------------------
_start:
    sub     sp, sp, #512         // scratch: timespecs, print buffer

    ldr     x0, [sp, #512]       // argc (saved stack slot trick: reload via x29?)
    // NOTE: we clobbered sp, so read argc/argv from the entry pointer held in x29
    // set below instead. (kept simple: capture before adjusting below)
    mov     x9, #512
    add     x9, sp, x9           // x9 = original sp
    ldr     x0, [x9]             // argc
    add     x10, x9, #8          // argv

    // defaults: 512 MiB, idx 0, count 1
    mov     x19, #512
    mov     x20, #0
    mov     x21, #1

    cmp     x0, #2
    b.lt    1f
    ldr     x0, [x10, #8]        // argv[1]
    bl      atoi
    mov     x19, x0
1:  cmp     x0, #0               // x0 is argc? no: compare argc saved in x9
    // (re-read argc)
    ldr     x11, [x9]
    cmp     x11, #3
    b.lt    3f
    ldr     x0, [x10, #16]       // argv[2]
    bl      atoi
    mov     x20, x0
3:  ldr     x11, [x9]
    cmp     x11, #4
    b.lt    4f
    ldr     x0, [x10, #24]       // argv[3]
    bl      atoi
    mov     x21, x0
4:
    // slice bytes = total_MiB * 1 MiB / count
    mov     x22, #1
    lsl     x22, x22, #20
    mul     x22, x22, x19
    udiv    x22, x22, x21

    // mmap(NULL, slice, PROT_READ|WRITE, MAP_PRIVATE|MAP_ANON, -1, 0)
    mov     x0, #0
    mov     x1, x22
    mov     x2, #3
    mov     x3, #0x22
    mov     x4, #-1
    mov     x5, #0
    mov     x8, #222
    svc     #0
    mov     x23, x0             // base
    bl      mark

    // fill (pre-fault) with 128-bit zero stores
    movi    v0.16b, #0x5a
    mov     x9, x23
    add     x10, x23, x22
5:  stp     q0, q0, [x9], #32
    stp     q0, q0, [x9], #32
    cmp     x9, x10
    b.lo    5b

    bl      mark
    // t0 = clock_gettime(CLOCK_MONOTONIC)
    mov     x0, #1
    add     x1, sp, #0
    mov     x8, #113
    svc     #0

    // streaming read
    movi    v0.16b, #0
    movi    v1.16b, #0
    movi    v2.16b, #0
    movi    v3.16b, #0
    mov     x9, x23
    add     x10, x23, x22
6:  prfm    pldl1keep, [x9, #512]
    ldp     q4, q5, [x9], #32
    ldp     q6, q7, [x9], #32
    eor     v0.16b, v0.16b, v4.16b
    eor     v1.16b, v1.16b, v5.16b
    eor     v2.16b, v2.16b, v6.16b
    eor     v3.16b, v3.16b, v7.16b
    cmp     x9, x10
    b.lo    6b

    bl      mark
    // t1
    mov     x0, #1
    add     x1, sp, #16
    mov     x8, #113
    svc     #0

    // ns = (s1-s0)*1e9 + (n1-n0)
    ldp     x0, x1, [sp]         // t0 sec, t0 nsec
    ldp     x2, x3, [sp, #16]    // t1 sec, t1 nsec
    sub     x2, x2, x0
    movz    x4, #0x3b9a, lsl #16
    movk    x4, #0xca00
    mul     x2, x2, x4
    sub     x3, x3, x1
    add     x24, x2, x3

    // checksum
    eor     v0.16b, v0.16b, v1.16b
    eor     v2.16b, v2.16b, v3.16b
    eor     v0.16b, v0.16b, v2.16b
    umov    x25, v0.d[0]

    bl      mark
    // print "<idx> <ns> <checksum>\n"
    add     x1, sp, #200         // buffer end
    mov     x26, x1
    mov     x0, x25
    bl      print_u64
    sub     x1, x1, #1
    mov     w2, #' '
    strb    w2, [x1]
    mov     x0, x24
    bl      print_u64
    sub     x1, x1, #1
    mov     w2, #' '
    strb    w2, [x1]
    mov     x0, x20
    bl      print_u64
    sub     x1, x1, #1
    mov     w2, #'\n'
    strb    w2, [x1]

    mov     x0, #1
    mov     x2, x26
    sub     x2, x2, x1
    mov     x8, #64
    svc     #0

    mov     x0, #0
    mov     x8, #93
    svc     #0
