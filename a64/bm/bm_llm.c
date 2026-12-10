// bm_llm.c - bare-metal Qwen3 inference on QEMU virt (Cortex-A53, EL1).
// No Linux, no libc. Weights blob at 0x50000000 (QEMU -initrd), DTB by scan.
#include <stdint.h>
typedef uint8_t u8; typedef uint32_t u32; typedef uint64_t u64; typedef int64_t i64;

#define UART ((volatile u32*)0x09000000)
static void uart_putc(char c) { while (UART[6] & (1u<<5)) {} UART[0]=(u32)(u8)c; }
static void uart_puts(const char *s) { while (*s) uart_putc(*s++); }
static void uart_hex(u64 v) { const char*h="0123456789abcdef"; uart_puts("0x");
    for(int i=15;i>=0;i--) uart_putc(h[(v>>(i*4))&15]); }
static void engine_write(int fd, const void *buf, int n) {
    (void)fd; const u8 *p=(const u8*)buf;
    for(int i=0;i<n;i++) uart_putc((char)p[i]);
}
#define MODEL ((const u8*)0x50000000)   // -device loader,file=...,addr=0x50000000
#include "engine.h"

void exc_report(u64 tag) {
    uart_puts("\nEXC tag="); uart_hex(tag);
    u64 esr; asm volatile("mrs %0, esr_el1" : "=r"(esr)); uart_puts(" ESR="); uart_hex(esr);
    u64 far; asm volatile("mrs %0, far_el1" : "=r"(far)); uart_puts(" FAR="); uart_hex(far);
    u64 elr; asm volatile("mrs %0, elr_el1" : "=r"(elr)); uart_puts(" ELR="); uart_hex(elr);
    uart_puts("\n");
}

static u64 find_dtb(void) {
    volatile u32 *p=(volatile u32*)(0x40000000ull+(2048ull<<20)-(16ull<<20));
    for(u64 i=0;i<(16u<<20)/4;i++) if(__builtin_bswap32(p[i])==0xd00dfeedu)
        return (u64)&p[i];
    return 0;
}
void exc_report(u64 tag);
void install_vbar(void);
void kmain(u64 x0) {
    (void)x0;
    install_vbar();
    uart_puts("bm-llm hello\nEL=");
    u64 el; asm volatile("mrs %0,CurrentEL":"=r"(el)); uart_hex(el); uart_puts("\n");
    uart_puts("dtb="); uart_hex(find_dtb()); uart_puts("\n");
    uart_puts("model="); uart_hex(*(volatile u32*)MODEL); uart_puts("\n");
    base=MODEL; H=(const Header*)MODEL;
    uart_puts("dim="); uart_hex(H->dim); uart_puts("\n"); tokenizer_init();

    const char *text = "Explain how a CPU cache works in 3 concise sentences.";
    int tlen=0; while(text[tlen]) tlen++;
    int np=build_prompt((const u8*)text, tlen, g_prompt);
    uart_puts("prompt="); uart_hex(np); uart_puts("\n");
    for(int i=0;i<np;i++) forward_token(g_prompt[i],i,g_logits);
    int next=argmax(g_logits,H->vocab_size);
    for(int step=0;step<64;step++){
        if(next==(int)H->eos1||next==(int)H->eos2) break;
        decode_token(next,1);
        if(step==63) break;
        forward_token(next,np+step,g_logits);
        next=argmax(g_logits,H->vocab_size);
    }
    uart_puts("\ndone\n");
    for(;;) asm volatile("wfi");
}
