// bm_smp.h - bare-metal PSCI CPU_ON core bring-up + spin-barrier work sharing.
// No syscalls, no libc. Primary is core 0; secondary cores 1-3 spin for work.
#include <stdint.h>
typedef uint64_t u64; typedef uint32_t u32;

#ifndef BM_PSCI_CONDUIT
#define BM_PSCI_CONDUIT hvc           // QEMU virt; real board uses smc
#endif
#define BM_STR_(x) #x
#define BM_STR(x) BM_STR_(x)

#define PSCI_CPU_ON 0xC4000003ull
static volatile u64 g_bm_online;
static volatile int g_bm_work;        // work generation
static volatile int g_bm_done;        // cores finished current generation
static void *g_bm_fn;
static void *g_bm_arg;
static u8 g_bm_stacks[4][32768] __attribute__((aligned(16)));

static void bm_psci(u64 fid, u64 a1, u64 a2, u64 a3) {
    register u64 x0 asm("x0") = fid, x1 asm("x1") = a1;
    register u64 x2 asm("x2") = a2, x3 asm("x3") = a3;
    asm volatile(BM_STR(BM_PSCI_CONDUIT) " #0" : "+r"(x0) : "r"(x1), "r"(x2), "r"(x3) : "memory");
}

// Secondary entry, context (x0) = stack top.
void bm_secondary(u64 ctx) {
    asm volatile("msr spsel, #1\n\tmov sp, %0" :: "r"(ctx) : "memory");
    u64 v; asm volatile("mrs %0, cpacr_el1" : "=r"(v)); v |= 3ull<<20;
    asm volatile("msr cpacr_el1, %0" :: "r"(v));
    u64 mpidr; asm volatile("mrs %0, mpidr_el1" : "=r"(mpidr));
    int id = (int)(mpidr & 3);
    __atomic_fetch_or(&g_bm_online, 1ull<<id, __ATOMIC_SEQ_CST);
    int seen = 0;
    for (;;) {
        int w;
        while ((w = __atomic_load_n(&g_bm_work,__ATOMIC_ACQUIRE)) == seen)
            asm volatile("yield");
        seen = w;
        if (g_bm_fn) ((void(*)(void*,int))g_bm_fn)(g_bm_arg, id);
        __atomic_fetch_add(&g_bm_done, 1, __ATOMIC_RELEASE);
    }
}

static void bm_smp_init(void) {
    u64 ep; asm volatile("adrp %0, bm_secondary\n\tadd %0, %0, :lo12:bm_secondary" : "=r"(ep));
    for (int i=1;i<4;i++)
        bm_psci(PSCI_CPU_ON, i, ep, (u64)&g_bm_stacks[i][32768-16]);
    for (volatile u64 i=0; i<50000000 && __atomic_load_n(&g_bm_online,__ATOMIC_ACQUIRE)!=0xe; i++) {}
}
