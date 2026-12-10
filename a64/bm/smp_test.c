// smp_test.c - PSCI CPU_ON secondary-core bring-up test for QEMU virt.
#include <stdint.h>
typedef uint8_t u8; typedef uint32_t u32; typedef uint64_t u64;

#define UART ((volatile u32*)0x09000000)
static void putc(char c){ while(UART[6]&(1u<<5)){} UART[0]=(u32)c; }
static void puts(const char*s){ while(*s) putc(*s++); }
static void hex(u64 v){ const char*h="0123456789abcdef"; for(int i=15;i>=0;i--) putc(h[(v>>(i*4))&15]); }

static volatile u64 g_online;              // bitmask of cores that reached secondary_entry
static u8 stacks[4][16384] __attribute__((aligned(16)));

void psci_cpu_on(u64 target, u64 entry, u64 ctx) {
    register u64 x0 asm("x0") = 0xC4000003ull;  // PSCI CPU_ON
    register u64 x1 asm("x1") = target;
    register u64 x2 asm("x2") = entry;
    register u64 x3 asm("x3") = ctx;
    asm volatile("hvc #0" : "+r"(x0) : "r"(x1), "r"(x2), "r"(x3) : "memory");
}

// Secondary entry: context (passed in x0 by PSCI) = &stacks[id] + top
void secondary_entry(u64 ctx) {
    asm volatile("msr spsel, #1\n\tmov sp, %0" :: "r"(ctx) : "memory");
    // enable FP/SIMD
    u64 v; asm volatile("mrs %0, cpacr_el1":"=r"(v)); v |= 3ull<<20; asm volatile("msr cpacr_el1, %0"::"r"(v));
    u64 mpidr; asm volatile("mrs %0, mpidr_el1":"=r"(mpidr));
    __atomic_fetch_or(&g_online, 1ull << (mpidr & 3), __ATOMIC_SEQ_CST);
    for(;;) asm volatile("wfi");
}

void kmain(u64 dtb) {
    (void)dtb;
    puts("SMP-TEST\n");
    for (int i=1;i<4;i++) {
        u64 st = (u64)&stacks[i][16384-16];
        u64 ep; asm volatile("adrp %0, secondary_entry\n\tadd %0, %0, :lo12:secondary_entry" : "=r"(ep));
        puts("smc>");
        psci_cpu_on(i, ep, st);
        puts("<smc");
        puts("on:");
        putc('0'+i);
    }
    // wait up to ~1s (spin) for all 4 cores
    for (volatile u64 i=0;i<50000000 && __atomic_load_n(&g_online,__ATOMIC_ACQUIRE)!=0xf;i++) {}
    puts("\nonline="); hex(g_online); puts("\n");
    for(;;) asm volatile("wfi");
}
