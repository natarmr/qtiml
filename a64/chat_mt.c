// generate.c - freestanding AArch64 Qwen3-0.6B generation with KV cache.
// Reads prompt token ids from PROMPT file (u32 LE), prefills, then greedily
// generates N tokens and writes them to stdout as u32 LE.
#include <stdint.h>
#include <arm_neon.h>
typedef uint8_t u8; typedef uint16_t u16; typedef int8_t i8;
typedef uint32_t u32; typedef int32_t i32; typedef uint64_t u64; typedef int64_t i64;

static i64 sys(i64 n, i64 a, i64 b, i64 c, i64 d, i64 e, i64 f) {
    register i64 x0 asm("x0") = a, x1 asm("x1") = b, x2 asm("x2") = c;
    register i64 x3 asm("x3") = d, x4 asm("x4") = e, x5 asm("x5") = f;
    register i64 x8 asm("x8") = n;
    asm volatile("svc #0" : "+r"(x0) : "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5), "r"(x8) : "memory");
    return x0;
}
#define OPENAT(d,p,f) sys(56,(d),(i64)(p),(f),0,0,0)
#define READ(fd,b,n) sys(63,(fd),(i64)(b),(n),0,0,0)
#define WRITE(fd,b,n) sys(64,(fd),(i64)(b),(n),0,0,0)
#define MMAP(a,l,pr,fl,fd,o) sys(222,(a),(l),(pr),(fl),(fd),(o))
#define EXIT(c) do { sys(94,(c),0,0,0,0,0); __builtin_unreachable(); } while (0)

typedef struct {
    u32 magic, version, dim, hidden_dim, n_layers, n_heads, n_kv_heads,
        head_dim, vocab_size, max_seq_len;
    float rms_eps, rope_theta;
    u32 eos1, eos2, ht_mask, flags;
    u64 off_tok, off_embed, off_layers, layer_stride, off_final_norm, file_size;
} Header;
static const Header *H; static const u8 *base;

#define MAXPOS 256
static float g_kc[28][MAXPOS][8][128];
static float g_vc[28][MAXPOS][8][128];
static float g_logits[151936];
static float g_x[1024], g_h[3072], g_buf[6144], g_q[2048], g_k[1024], g_v[1024], g_o[1024], g_d[1024];
static int g_prompt[4096];

static float fsqrtf(float x) { float r; asm("fsqrt %s0, %s1" : "=w"(r) : "w"(x)); return r; }
static float fexpf(float x) {
    const float lo=-87.33654f, hi=88.37626f, log2e=1.4426950408889634f;
    const float lh=0.693359375f, ll=-0.00021219444f;
    const float c2=0.5f,c3=0.1666666716337204f,c4=0.0416666679084301f;
    const float c5=0.008333333767950535f,c6=0.0013888889225199819f;
    if (x<lo) return 0.0f; if (x>hi) x=hi;
    float kf=__builtin_roundf(x*log2e), r=(x-kf*lh)-kf*ll;
    float p=c6; p=p*r+c5; p=p*r+c4; p=p*r+c3; p=p*r+c2; p=p*r+1.0f; p=p*r+1.0f;
    u32 bits=((u32)((i32)kf+127))<<23; float pw;
    __builtin_memcpy(&pw,&bits,4); return p*pw;
}
static float rmsnorm(float *o,const float *x,const float *w,int n,float eps){
    float ss=0; for(int i=0;i<n;i++) ss+=x[i]*x[i];
    float inv=1.0f/fsqrtf(ss/(float)n+eps);
    for(int i=0;i<n;i++) o[i]=x[i]*inv*w[i];
    return inv;
}
static void silu_mul(float *g,const float *u,int n){
    for(int i=0;i<n;i++){float v=g[i]; float e=fexpf(-(v<0?-v:v));
        float num=v<0?e:1.0f; g[i]=(v*num)/(1.0f+e)*u[i];}
}
static float h2f(u16 h){
    u32 s=(u32)(h&0x8000)<<16, e=(h>>10)&0x1f, m=h&0x3ff, bits;
    if(e==0){ if(m==0) bits=s; else {int sh=0; while(!(m&0x400)&&sh<10){m<<=1;sh++;} e=1-sh; m&=0x3ff; bits=s|((u32)(e+112)<<23)|((u32)m<<13);} }
    else if(e==31) bits=s|0x7f800000u|((u32)m<<13);
    else bits=s|((u32)(e+112)<<23)|((u32)m<<13);
    float f; __builtin_memcpy(&f,&bits,4); return f;
}
// ---- raw clone()/futex thread pool (no libc) ----
#define CLONE_FLAGS 0x100|0x200|0x400|0x800|0x10000|0x40000  // VM|FS|FILES|SIGHAND|THREAD|SYSVSEM
#define FUTEX_WAIT 0
#define FUTEX_WAKE 1
static i64 futex(volatile int *u, int op, int val, int n) {
    return sys(98, (i64)u, op, val, n, 0, 0);
}
static int g_nth = 3;                       // worker threads
static volatile int g_work, g_done, g_ready;
static int g_wm, g_wk;
static float *g_out; static const u8 *g_w; static const float *g_work_x;
static u8 g_stacks[3][65536] __attribute__((aligned(16)));

static void matvec_range(float *o,const u8 *w,const float *x,int m0,int m1,int K);
static int worker(void *arg) {
    (void)arg;
    __atomic_fetch_add(&g_ready, 1, __ATOMIC_SEQ_CST);
    futex(&g_ready, FUTEX_WAKE, 1, 1);
    int mywork = 0;
    for (;;) {
        int w;
        while ((w = __atomic_load_n(&g_work, __ATOMIC_ACQUIRE)) == mywork)
            futex((int*)&g_work, FUTEX_WAIT, w, 0);
        mywork = w;
        int id = (int)(long)arg;
        int per = g_wm / (g_nth+1), rem = g_wm % (g_nth+1);
        int m0 = id*per + (id<rem?id:rem);
        int m1 = m0 + per + (id<rem);
        matvec_range(g_out,g_w,g_work_x,m0,m1,g_wk);
        __atomic_fetch_add(&g_done, 1, __ATOMIC_RELEASE);
        futex((int*)&g_done, FUTEX_WAKE, 1, 0);
    }
    return 0;
}
static void pool_init(void) {
    for (int i=0;i<g_nth;i++) {
        u8 *st = g_stacks[i] + 65536 - 16;
        i64 tid = sys(220, CLONE_FLAGS, (i64)st, 0,0,0,0);
        if (tid == 0) { worker((void*)(long)i); EXIT(0); }
    }
    while (__atomic_load_n(&g_ready,__ATOMIC_ACQUIRE) < g_nth)
        futex((int*)&g_ready, FUTEX_WAIT, g_ready, 0);
}

static void matvec_range(float *o,const u8 *w,const float *x,int m0,int m1,int K){
    int nb=K/32, stride=K+nb*2;
    for(int m=m0;m<m1;m++){
        const u8 *row=w+(u64)m*stride; const i8 *q=(const i8*)row;
        const u16 *sc=(const u16*)(row+K); float acc=0;
        for(int b=0;b<nb;b++){
            const i8 *p=q+b*32; const float *xx=x+b*32;
            int8x16_t w0=vld1q_s8(p), w1=vld1q_s8(p+16);
            int16x8_t s0=vmovl_s8(vget_low_s8(w0)), s1=vmovl_high_s8(w0);
            int16x8_t s2=vmovl_s8(vget_low_s8(w1)), s3=vmovl_high_s8(w1);
            float32x4_t a0=vmulq_f32(vcvtq_f32_s32(vmovl_s16(vget_low_s16(s0))), vld1q_f32(xx));
            a0=vmlaq_f32(a0,vcvtq_f32_s32(vmovl_high_s16(s0)),vld1q_f32(xx+4));
            a0=vmlaq_f32(a0,vcvtq_f32_s32(vmovl_s16(vget_low_s16(s1))),vld1q_f32(xx+8));
            a0=vmlaq_f32(a0,vcvtq_f32_s32(vmovl_high_s16(s1)),vld1q_f32(xx+12));
            float32x4_t a1=vmulq_f32(vcvtq_f32_s32(vmovl_s16(vget_low_s16(s2))), vld1q_f32(xx+16));
            a1=vmlaq_f32(a1,vcvtq_f32_s32(vmovl_high_s16(s2)),vld1q_f32(xx+20));
            a1=vmlaq_f32(a1,vcvtq_f32_s32(vmovl_s16(vget_low_s16(s3))),vld1q_f32(xx+24));
            a1=vmlaq_f32(a1,vcvtq_f32_s32(vmovl_high_s16(s3)),vld1q_f32(xx+28));
            float dot=vaddvq_f32(a0)+vaddvq_f32(a1);
            acc+=dot*h2f(sc[b]);
        }
        o[m]=acc;
    }
}
static void matvec(float *o,const u8 *w,const float *x,int M,int K){
    g_out=o; g_w=w; g_work_x=x; g_wm=M; g_wk=K;
    int per=M/(g_nth+1), rem=M%(g_nth+1);
    int id=g_nth;                                  // main thread's chunk
    int m0=id*per + (id<rem?id:rem);
    int m1=m0+per+(id<rem);
    __atomic_store_n(&g_done,0,__ATOMIC_RELEASE);
    __atomic_fetch_add(&g_work,1,__ATOMIC_RELEASE);
    futex((int*)&g_work,FUTEX_WAKE,g_nth,0);
    matvec_range(o,w,x,m0,m1,K);
    while (__atomic_load_n(&g_done,__ATOMIC_ACQUIRE) < g_nth)
        futex((int*)&g_done,FUTEX_WAIT,g_done,1);
}
static void dequant_embed(float *o,int tok){
    int D=H->dim, nb=D/32, stride=D+nb*2;
    const u8 *row=base+H->off_embed+(u64)tok*stride;
    const i8 *q=(const i8*)row; const u16 *sc=(const u16*)(row+D);
    for(int b=0;b<nb;b++) for(int i=0;i<32;i++) o[b*32+i]=(float)q[b*32+i]*h2f(sc[b]);
}
#define LOG_THETA 13.815510557964274
static double dexp(double x){
    const double log2e=1.44269504088896340736, ln2=0.69314718055994530942;
    double kd=__builtin_round(x*log2e), r=x-kd*ln2;
    double p=1.0/3628800.0;
    p=p*r+1.0/40320.0; p=p*r+1.0/5040.0; p=p*r+1.0/720.0;
    p=p*r+1.0/120.0; p=p*r+1.0/24.0; p=p*r+1.0/6.0;
    p=p*r+0.5; p=p*r+1.0; p=p*r+1.0;
    u64 bits=(u64)((i64)kd+1023)<<52; double pw;
    __builtin_memcpy(&pw,&bits,8); return p*pw;
}
static void dsincos(double x,double *so,double *co){
    const double ip=0.63661977236758134308, ph=1.5707963267341256, pl=6.077100506506192e-11;
    double qd=__builtin_round(x*ip); i64 q=(i64)qd;
    double r=(x-qd*ph)-qd*pl, r2=r*r;
    double sp=-2.505210838544e-8;
    sp=sp*r2+2.75573192239859e-6; sp=sp*r2-1.984126984126984e-4;
    sp=sp*r2+8.333333333333333e-3; sp=sp*r2-0.16666666666666666;
    sp=sp*r2+1.0; double sr=r*sp;
    double cp=-2.7557319223986e-7;
    cp=cp*r2+2.48015873015873e-5; cp=cp*r2-1.388888888888889e-3;
    cp=cp*r2+0.04166666666666666; cp=cp*r2-0.5; cp=cp*r2+1.0;
    switch((int)(q&3)){
        case 0:*so=sr;*co=cp;break; case 1:*so=cp;*co=-sr;break;
        case 2:*so=-sr;*co=-cp;break; default:*so=-cp;*co=sr;break;
    }
}
static void rope(float *v,int nh,int hd,int pos){
    int half=hd/2;
    for(int i=0;i<half;i++){
        double inv=dexp(-LOG_THETA*(2.0*(double)i)/(double)hd);
        double cs,sn; dsincos((double)pos*inv,&sn,&cs);
        float c=(float)cs,s=(float)sn;
        for(int h=0;h<nh;h++){float *p=v+h*hd; float a=p[i],b=p[i+half];
            p[i]=a*c-b*s; p[i+half]=b*c+a*s;}
    }
}

// ---- BPE tokenizer from .asmbin ----
static const u32 *b2t, *tokoffs;
static const u8 *tokbytes;
static const u8 *htab;
static u32 ht_mask;
static void tokenizer_init(void) {
    const u8 *T = base + H->off_tok;
    const u64 *o = (const u64*)T;
    b2t = (const u32*)(T + o[0]);
    tokoffs = (const u32*)(T + o[1]);
    tokbytes = T + o[2];
    htab = T + o[3];
    ht_mask = H->ht_mask;
}
static int ht_lookup(int left, int right, u32 *merged, u32 *rank) {
    u64 key = ((u64)(u32)left << 32) | (u32)right;
    u32 slot = (u32)(((key * 0x9E3779B97F4A7C15ull) >> 45) & ht_mask);
    for (;;) {
        const u8 *e = htab + (u64)slot*16;
        u32 r; __builtin_memcpy(&r, e+12, 4);
        if (r == 0xFFFFFFFFu) return 0;
        u64 k; __builtin_memcpy(&k, e, 8);
        if (k == key) {
            __builtin_memcpy(merged, e+8, 4); *rank = r; return 1;
        }
        slot = (slot + 1) & ht_mask;
    }
}
static int encode_bpe(const u8 *text, int len, int *out) {
    int n = 0;
    for (int i = 0; i < len; i++) out[n++] = (int)b2t[text[i]];
    for (;;) {
        u32 best_rank = 0xFFFFFFFFu; int best_i = -1, best_c = -1;
        for (int i = 0; i < n-1; i++) {
            u32 c, r;
            if (ht_lookup(out[i], out[i+1], &c, &r) && r < best_rank) {
                best_rank = r; best_i = i; best_c = (int)c;
            }
        }
        if (best_i < 0) break;
        out[best_i] = best_c;
        for (int i = best_i+1; i < n-1; i++) out[i] = out[i+1];
        n--;
    }
    return n;
}
// chat template: <|im_start|>user\n + BPE(text) + <|im_end|>\n<|im_start|>assistant\n + <think>\n\n</think>\n\n
static int build_prompt(const u8 *text, int len, int *out) {
    int p[3] = {151644,872,198}; int n=0;
    for (int i=0;i<3;i++) out[n++]=p[i];
    int b[4096]; int nb = encode_bpe(text, len, b);
    for (int i=0;i<nb;i++) out[n++]=b[i];
    int tail[9] = {151645,198,151644,77091,198,151667,271,151668,271};
    for (int i=0;i<9;i++) out[n++]=tail[i];
    return n;
}
static void decode_token(int tid, int fd) {
    if (tid<0||tid>=(int)H->vocab_size) return;
    u32 a=tokoffs[tid], b=tokoffs[tid+1];
    WRITE(fd, tokbytes+a, b-a);
}

static void forward_token(int tok,int pos,float *logits){
    int D=H->dim,HD=H->head_dim,NH=H->n_heads,NKV=H->n_kv_heads;
    int HID=H->hidden_dim,QD=NH*HD,KVD=NKV*HD,grp=NH/NKV;
    float *x=g_x,*h=g_h,*buf=g_buf,*q=g_q,*k=g_k,*v=g_v,*o=g_o,*d=g_d;
    dequant_embed(x,tok);
    for(int l=0;l<(int)H->n_layers;l++){
        const u8 *L=base+H->off_layers+(u64)l*H->layer_stride;
        const float *inorm=(const float*)L, *qnorm=(const float*)(L+D*4);
        const float *knorm=(const float*)(L+D*4+HD*4), *pnorm=(const float*)(L+D*4+2*HD*4);
        const u8 *m=L+2*D*4+2*HD*4;
        rmsnorm(h,x,inorm,D,H->rms_eps);
        matvec(q,m,h,QD,D); m+=QD*(D+D/32*2);
        matvec(k,m,h,KVD,D); m+=KVD*(D+D/32*2);
        matvec(v,m,h,KVD,D); m+=KVD*(D+D/32*2);
        for(int i=0;i<NH;i++) rmsnorm(q+i*HD,q+i*HD,qnorm,HD,H->rms_eps);
        for(int i=0;i<NKV;i++) rmsnorm(k+i*HD,k+i*HD,knorm,HD,H->rms_eps);
        rope(q,NH,HD,pos); rope(k,NKV,HD,pos);
        // store K,V
        for(int i=0;i<KVD;i++){ int kh=i/HD; g_kc[l][pos][kh][i%HD]=k[i]; g_vc[l][pos][kh][i%HD]=v[i]; }
        // attention over 0..pos
        float scale=1.0f/fsqrtf((float)HD);
        for(int head=0;head<NH;head++){
            int kh=head/grp; float scores[MAXPOS];
            for(int t=0;t<=pos;t++){
                float s=0; for(int i=0;i<HD;i++) s+=g_kc[l][t][0][kh*HD+i]*q[head*HD+i];
                scores[t]=s*scale;
            }
            float mx=scores[0]; for(int t=1;t<=pos;t++) if(scores[t]>mx) mx=scores[t];
            float sum=0; for(int t=0;t<=pos;t++){ scores[t]=fexpf(scores[t]-mx); sum+=scores[t]; }
            float att[128];
            for(int i=0;i<HD;i++) att[i]=0;
            for(int t=0;t<=pos;t++){ float p=scores[t]/sum;
                for(int i=0;i<HD;i++) att[i]+=p*g_vc[l][t][0][kh*HD+i]; }
            for(int i=0;i<HD;i++) h[head*HD+i]=att[i];   // use h as att buffer
        }
        matvec(o,m,h,D,QD); m+=D*(QD+QD/32*2);
        for(int i=0;i<D;i++) x[i]+=o[i];
        rmsnorm(h,x,pnorm,D,H->rms_eps);
        matvec(buf,m,h,HID,D); m+=HID*(D+D/32*2);
        matvec(buf+HID,m,h,HID,D); m+=HID*(D+D/32*2);
        silu_mul(buf,buf+HID,HID);
        matvec(d,m,buf,D,HID);
        for(int i=0;i<D;i++) x[i]+=d[i];
    }
    rmsnorm(h,x,(const float*)(base+H->off_final_norm),D,H->rms_eps);
    matvec(logits,base+H->off_embed,h,H->vocab_size,D);
}
static int argmax(const float *v,int n){int b=0; for(int i=1;i<n;i++) if(v[i]>v[b]) b=i; return b;}

void _start(void){
    int fd=(int)OPENAT(-100,"/home/arduino/qwen3-0.6b-q8_0.asmbin",0);
    if(fd<0) EXIT(2);
    void *mp=(void*)MMAP(0,643469504,3,2,fd,0);
    if((i64)mp<0) EXIT(3);
    base=(const u8*)mp; H=(const Header*)mp;
    tokenizer_init();
    pool_init();
    int pfd=(int)OPENAT(-100,"/home/arduino/prompt.txt",0);
    if(pfd<0) EXIT(4);
    u8 text[4096]; int len=(int)READ(pfd,text,4096);
    if(len<=0) EXIT(5);
    int np=build_prompt(text,len,g_prompt);
    if(np>=MAXPOS) EXIT(6);
    for(int i=0;i<np;i++) forward_token(g_prompt[i],i,g_logits);
    int next=argmax(g_logits,H->vocab_size);
    for(int step=0;step<128;step++){
        if(next==(int)H->eos1||next==(int)H->eos2) break;
        decode_token(next,1);
        if(step==127) break;
        forward_token(next,np+step,g_logits);
        next=argmax(g_logits,H->vocab_size);
    }
    EXIT(0);
}
