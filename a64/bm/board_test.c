// board_test.c - minimal real-board bare-metal test via kexec.
// Writes magic into reserved RAM (0x60000000), checks TSENS temperature,
// touches the GENI debug UART, then reboots via PSCI SYSTEM_RESET.
#include <stdint.h>
typedef uint8_t u8; typedef uint32_t u32; typedef uint64_t u64; typedef int64_t i64;

#define TSENS_BASE 0x04411000ul
#define UART_BASE  0x04a90000ul
#define MAGIC_ADDR 0x60000000ul          // reserved-memory region from DT

static volatile u32 *tsens = (volatile u32*)TSENS_BASE;
static volatile u32 *uart  = (volatile u32*)UART_BASE;
static volatile u32 *magic = (volatile u32*)MAGIC_ADDR;

static void uart_putc(char c) { *uart = (u32)(u8)c; for (volatile int d=0;d<200;d++); }
static void uart_puts(const char *s) { while(*s) uart_putc(*s++); }

// TSENS code -> deci-C: degc = (code*1000 - 263600)/3280
static int temp_degc(void) {
    u32 code = tsens[0xa0/4 + 3] & 0x3ff;     // sensor 3 = CPU0
    return (int)(((long long)code*1000 - 263600)/3280);
}

static void psci_reset(void) {
    register u64 x0 asm("x0") = 0x60000000ul;   // PSCI SYSTEM_RESET
    asm volatile("smc #0" : "+r"(x0) : : "memory");
    for(;;) asm volatile("wfi");
}

void kmain(u64 dtb) {
    (void)dtb;
    magic[0] = 0x514f4e55;   // "UNOQ"
    magic[1] = 0x54455354;   // "TEST"
    magic[2] = (u32)temp_degc();
    magic[3] = 1;            // reached kmain
    uart_puts("BM-UNOQ-HELLO\n");
    // short burst: 2 million iterations, check temp every 100k
    for (u64 i=0; i<2000000; i++) {
        if ((i & 0xfffff) == 0) {
            magic[4] = (u32)i;
            magic[5] = (u32)temp_degc();
            if (magic[5] > 85) { magic[6] = 0xdead; break; }
        }
    }
    magic[7] = 0xc0ffee;
    psci_reset();
}
