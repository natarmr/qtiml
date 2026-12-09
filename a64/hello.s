// hello.s - freestanding AArch64 Linux hello world (no libc)
// build: tools/a64build.sh hello.s hello.elf
// run:   qemu-aarch64-static ./hello.elf  (or natively on the Uno Q)

    .text
    .global _start
_start:
    mov     x0, #1                  // fd = stdout
    adr     x1, msg                 // buf
    mov     x2, #(msg_end - msg)    // len
    mov     x8, #64                // write
    svc     #0

    mov     x0, #0                 // exit status
    mov     x8, #93                // exit
    svc     #0

msg:
    .ascii  "hello from aarch64\n"
msg_end:
