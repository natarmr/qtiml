// board_chat.c - full Qwen3 chat on real Arduino Uno Q, loaded via kexec.
// Output via GENI debug UART (0x04a90000). TSENS guard halts above 85 C.
#include <stdint.h>
typedef uint8_t u8; typedef uint16_t u16; typedef int8_t i8;
typedef uint32_t u32; typedef int32_t i32; typedef uint64_t u64; typedef int64_t i64;

#define UART_BASE 0x04a90000ul
#define TSENS_BASE 0x04411000ul
static volatile u32 *uart = (volatile u32*)UART_BASE;
static void uart_putc(char c) { *uart = (u32)(u8)c; for(volatile int d=0;d<100;d++); }
static void engine_write(int fd, const void *buf, int n) {
    (void)fd; const u8 *p=(const u8*)buf;
    for(int i=0;i<n;i++) uart_putc((char)p[i]);
}
static int hot(void) {
    u32 code = *(volatile u32*)(TSENS_BASE + 0xa0 + 3*4) & 0x3ff;
    return ((long long)code*1000 - 263600)/3280 > 85;
}
#define BM_SMP 1
#define BM_PSCI_CONDUIT smc
#include "bm_smp.h"
#include "engine.h"

void psci_reset(void) {
    register u64 x0 asm("x0") = 0x60000000ul;
    asm volatile("smc #0" : "+r"(x0) : : "memory");
    for(;;) asm volatile("wfi");
}
void kmain(u64 dtb) {
    (void)dtb;
    extern char _end[];
    u64 wa; asm volatile("adrp %0, _end\n\tadd %0, %0, :lo12:_end" : "=r"(wa));
    base = (const u8*)wa; H = (const Header*)base;
    engine_write(2,"\nBM-CHAT-START\n",15);
    bm_smp_init();
    engine_write(2,"SMP-OK\n",7);
    tokenizer_init();
    const char *text = "Explain how a CPU cache works in 3 concise sentences.";
    int tlen=0; while(text[tlen]) tlen++;
    int np = build_prompt((const u8*)text, tlen, g_prompt);
    if (hot()) { engine_write(2,"HOT-HALT\n",9); psci_reset(); }
    for(int i=0;i<np;i++) { forward_token(g_prompt[i],i,g_logits); if(hot()){ engine_write(2,"HOT-HALT\n",9); psci_reset(); } }
    int next = argmax(g_logits,H->vocab_size);
    for(int step=0;step<64;step++) {
        if(next==(int)H->eos1||next==(int)H->eos2) break;
        if (hot()) { engine_write(2,"HOT-HALT\n",9); break; }
        decode_token(next,1);
        if(step==63) break;
        forward_token(next,np+step,g_logits);
        next=argmax(g_logits,H->vocab_size);
    }
    engine_write(2,"\nBM-CHAT-DONE\n",14);
    psci_reset();
}
