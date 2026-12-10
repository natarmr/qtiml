// repl.c - freestanding AArch64 persistent multi-turn chat (Linux ELF, no libc).
// Keeps g_kc/g_vc + g_chat_pos alive across turns in the same process, and
// auto-saves/restores them to a file so separate CLI invocations also remember.
#include <stdint.h>
typedef uint8_t u8; typedef uint16_t u16; typedef int8_t i8;
typedef uint32_t u32; typedef int32_t i32; typedef uint64_t u64; typedef int64_t i64;

// ---- raw syscalls (AArch64: nr=x8, args=x0..x5) ----
static i64 sys(i64 n, i64 a, i64 b, i64 c, i64 d, i64 e, i64 f) {
    register i64 x0 asm("x0")=a, x1 asm("x1")=b, x2 asm("x2")=c;
    register i64 x3 asm("x3")=d, x4 asm("x4")=e, x5 asm("x5")=f;
    register i64 x8 asm("x8")=n;
    asm volatile("svc #0" : "+r"(x0) : "r"(x1),"r"(x2),"r"(x3),"r"(x4),"r"(x5),"r"(x8) : "memory");
    return x0;
}
#define OPENAT(d,p,f) sys(56,(d),(i64)(p),(f),0,0,0)
#define READ(fd,b,n)  sys(63,(fd),(i64)(b),(n),0,0,0)
#define WRITE(fd,b,n) sys(64,(fd),(i64)(b),(n),0,0,0)
#define CLOSE(fd)     sys(57,(fd),0,0,0,0,0)
#define MMAP(a,l,pr,fl,fd,o) sys(222,(a),(l),(pr),(fl),(fd),(o))
#define LSEEK(fd,off,wh) sys(62,(fd),(off),(wh),0,0,0)
#define EXIT(c) do { sys(93,(c),0,0,0,0,0); __builtin_unreachable(); } while(0)

static void engine_write(int fd, const void *buf, int n) { WRITE(fd, buf, n); }
#include "engine.h"

static int g_chat_pos = 0;
static const char *KV_FILE = "/home/arduino/kv.bin";
#define KV_MAGIC 0x314d514f4e55ULL   // "UNOQM1"
#define KV_VERSION 1

static void kv_save(void) {
    int fd = (int)sys(56, -100, (i64)KV_FILE, 577, 0644, 0, 0);
    if (fd < 0) return;
    u64 hdr[2] = { KV_MAGIC, (u64)g_chat_pos };
    WRITE(fd, hdr, 16);
    WRITE(fd, g_kc, sizeof(g_kc));
    WRITE(fd, g_vc, sizeof(g_vc));
    CLOSE(fd);
}
static int kv_load(void) {
    int fd = (int)OPENAT(-100, KV_FILE, 0);
    if (fd < 0) return 0;
    u64 hdr[2] = {0,0};
    if (READ(fd, hdr, 16) != 16 || hdr[0] != KV_MAGIC || hdr[1] == 0 || hdr[1] >= MAXPOS) { CLOSE(fd); return 0; }
    g_chat_pos = (int)hdr[1];
    READ(fd, g_kc, sizeof(g_kc));
    READ(fd, g_vc, sizeof(g_vc));
    CLOSE(fd);
    return 1;
}
static void kv_clear(void) {
    g_chat_pos = 0;
    // zero both caches (needed so a fresh session doesn't use stale KV)
    for (u64 i=0;i<sizeof(g_kc);i++) ((u8*)g_kc)[i]=0;
    for (u64 i=0;i<sizeof(g_vc);i++) ((u8*)g_vc)[i]=0;
    int fd = (int)sys(56, -100, (i64)KV_FILE, 577, 0644, 0, 0);
    if (fd>=0) { CLOSE(fd); }
}

// Read a line from stdin (fd 0) into buf; returns length, -1 on EOF.
static int read_line(u8 *buf, int cap) {
    int n = 0;
    for (;;) {
        u8 c;
        i64 r = READ(0, &c, 1);
        if (r <= 0) return n > 0 ? n : -1;
        if (c == '\n' || c == '\r') break;
        if (n < cap-1) buf[n++] = c;
    }
    buf[n] = 0;
    return n;
}

// Build the user-turn tokens (same template every turn):
// <|im_start|>user\n + BPE(text) + <|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n
static int build_turn(const u8 *text, int len, int *out) {
    int pre[3] = {151644,872,198};
    int b[4096]; int nb = encode_bpe(text,len,b);
    int tail[9] = {151645,198,151644,77091,198,151667,271,151668,271};
    int n=0;
    for(int i=0;i<3;i++) out[n++]=pre[i];
    for(int i=0;i<nb;i++) out[n++]=b[i];
    for(int i=0;i<9;i++) out[n++]=tail[i];
    return n;
}

static void greet(void) {
    const char *s = "\n=== Uno Q chat (persistent KV) ===\n"
                    "type a message, /clear to reset, /quit to exit, Ctrl-D to end\n";
    int n=0; while(s[n]) n++; WRITE(1,s,n);
}

void _start(void) {
    int fd=(int)OPENAT(-100,"/home/arduino/qwen3-0.6b-q8_0.asmbin",0);
    if(fd<0) EXIT(2);
    void *mp=(void*)MMAP(0,643469504,3,2,fd,0);
    if((i64)mp<0) EXIT(3);
    base=(const u8*)mp; H=(const Header*)mp;
    tokenizer_init();
    greet();
    if (!kv_load()) kv_clear();
    else { const char *s="[restored KV cache]\n"; WRITE(1,s,19); }

    u8 line[4096];
    for (;;) {
        WRITE(1,"> ",2);
        int len = read_line(line, sizeof(line));
        if (len < 0) break;
        if (len == 0) continue;
        if (line[0]=='q'||line[0]=='Q'||(line[0]=='/'&&line[1]=='q')) break;                 // /quit
        if (line[0]=='/' && line[1]=='c') { kv_clear();           // /clear
            const char *s="[cleared]\n"; WRITE(1,s,10); continue; }

        int np = build_turn(line,len,g_prompt);
        if (g_chat_pos + np + 128 >= MAXPOS) {
            const char *s="[context full - type /clear]\n"; WRITE(1,s,28);
            continue;
        }
        for(int i=0;i<np;i++) forward_token(g_prompt[i],g_chat_pos++,g_logits);
        int next = argmax(g_logits,H->vocab_size);
        int emitted = 0;
        for(int step=0;step<128;step++) {
            if(next==(int)H->eos1||next==(int)H->eos2) break;
            decode_token(next,1); emitted++;
            forward_token(next,g_chat_pos++,g_logits);
            next=argmax(g_logits,H->vocab_size);
        }
        // close assistant turn in KV cache without printing
        int close_ids[2] = {151645,198};
        if (g_chat_pos+2 < MAXPOS) {
            forward_token(close_ids[0],g_chat_pos++,g_logits);
            forward_token(close_ids[1],g_chat_pos++,g_logits);
        }
        kv_save();
        WRITE(1,"\n",1);
    }
    EXIT(0);
}
