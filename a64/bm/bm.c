// bm.c - minimal bare-metal kernel for QEMU virt (Cortex-A53, EL1/EL2)
#include <stdint.h>
typedef uint8_t u8; typedef uint32_t u32; typedef uint64_t u64; typedef int64_t i64;

#define UART ((volatile u32*)0x09000000)

static void uart_putc(char c) {
    while (UART[6] & (1u<<5)) {}        // FR.TXFF
    UART[0] = (u32)(u8)c;              // DR
}
static void uart_puts(const char *s) { while (*s) uart_putc(*s++); }
static void uart_hex(u64 v) {
    const char *h = "0123456789abcdef";
    uart_puts("0x");
    for (int i = 15; i >= 0; i--) uart_putc(h[(v >> (i*4)) & 15]);
}
static inline u64 read_currentel(void) { u64 v; asm volatile("mrs %0, CurrentEL" : "=r"(v)); return v; }

void kmain(u64 dtb) {
    uart_puts("baremetal hello\n");
    uart_puts("CurrentEL=");  uart_hex(read_currentel());
    uart_puts("\nmidr=");     { u64 v; asm volatile("mrs %0, midr_el1" : "=r"(v)); uart_hex(v); }
    uart_puts("\ndt=");       uart_hex(dtb);
    uart_puts("\n");
    if (dtb == 0) {
        // QEMU places the DTB at the top of RAM; scan the last 8 MiB for FDT magic
        volatile u32 *p = (volatile u32*)(0x40000000ull + (2048ull<<20) - (8ull<<20));
        for (u64 i = 0; i < (8u<<20)/4; i++) {
            if (p[i] == 0xd00dfeed) { dtb = (u64)&p[i]; break; }
        }
        uart_puts("scanned dtb="); uart_hex(dtb); uart_puts("\n");
    }
    if (dtb) {
        u32 magic = *(volatile u32*)dtb;
        u32 totalsize = __builtin_bswap32(*(volatile u32*)(dtb+4));
        uart_puts("FDT magic="); uart_hex(magic);
        uart_puts(" size=");    uart_hex(totalsize);
        uart_puts("\n");
    }
    for (;;) asm volatile("wfi");
}
