// forward.c - freestanding AArch64 single-token Qwen3-0.6B forward pass.
// Mirrors scripts/verify_ref.py: matvec_q8_f32 (dequantized weights x FP32 act).
// No libc, no KV cache yet (pos=0 only). Prints FP32 logits as raw binary.
#include <stdint.h>

typedef uint8_t  u8;
typedef int8_t   i8;
typedef uint16_t u16;
typedef uint32_t u32;
typedef int32_t  i32;
typedef uint64_t u64;
typedef int64_t  i64;

// ---- syscalls (AArch64: nr x8, args x0-x5) ----
static i64 sys(i64 n, i64 a, i64 b, i64 c, i64 d, i64 e, i64 f) {
    register i64 x0 asm("x0") = a, x1 asm("x1") = b, x2 asm("x2") = c;
    register i64 x3 asm("x3") = d, x4 asm("x4") = e, x5 asm("x5") = f;
    register i64 x8 asm("x8") = n;
    asm volatile("svc #0" : "+r"(x0) : "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5), "r"(x8) : "memory");
    return x0;
}
#define OPENAT(dir, path, flags) sys(56, (dir), (i64)(path), (flags), 0, 0, 0)
#define READ(fd, buf, n) sys(63, (fd), (i64)(buf), (n), 0, 0, 0)
#define WRITE(fd, buf, n) sys(64, (fd), (i64)(buf), (n), 0, 0, 0)
#define MMAP(addr, len, prot, flags, fd, off) sys(222, (addr), (len), (prot), (flags), (fd), (off))
#define EXIT(c) do { sys(93, (c), 0, 0, 0, 0, 0); __builtin_unreachable(); } while (0)

// ---- .asmbin header (v2, little endian) ----
typedef struct {
    u32 magic, version, dim, hidden_dim, n_layers, n_heads, n_kv_heads,
        head_dim, vocab_size, max_seq_len;
    float rms_eps, rope_theta;
    u32 eos1, eos2, ht_mask, flags;
    u64 off_tok, off_embed, off_layers, layer_stride, off_final_norm, file_size;
} Header;

static const Header *H;
static const u8 *base;
static float g_logits[151936];
static float g_x[1024], g_h[3072], g_buf[6144], g_q[2048], g_k[1024], g_v[1024], g_o[1024], g_d[1024];

// ---- math (freestanding) ----
static float fsqrtf(float x) {
    float r; asm("fsqrt %s0, %s1" : "=w"(r) : "w"(x)); return r;
}
// fast expf: same Cody-Waite + degree-6 Horner as shared/math.asm
static float fexpf(float x) {
    const float lo = -87.33654f, hi = 88.37626f, log2e = 1.4426950408889634f;
    const float ln2hi = 0.693359375f, ln2lo = -0.00021219444f;
    const float c2 = 0.5f, c3 = 0.1666666716337204f, c4 = 0.0416666679084301f;
    const float c5 = 0.008333333767950535f, c6 = 0.0013888889225199819f;
    if (x < lo) return 0.0f;
    if (x > hi) x = hi;
    float kf = __builtin_roundf(x * log2e);
    float r = (x - kf * ln2hi) - kf * ln2lo;
    float p = c6;
    p = p * r + c5; p = p * r + c4; p = p * r + c3;
    p = p * r + c2; p = p * r + 1.0f; p = p * r + 1.0f;
    i32 ki = (i32)kf + 127;
    u32 bits = (u32)ki << 23;
    float pow2; __builtin_memcpy(&pow2, &bits, 4);
    return p * pow2;
}
static float rmsnorm(float *out, const float *x, const float *w, int n, float eps) {
    float ss = 0.0f;
    for (int i = 0; i < n; i++) ss += x[i] * x[i];
    float inv = 1.0f / fsqrtf(ss / (float)n + eps);
    for (int i = 0; i < n; i++) out[i] = x[i] * inv * w[i];
    return inv;
}
static void silu_mul(float *g, const float *u, int n) {
    for (int i = 0; i < n; i++) {
        float v = g[i];
        float e = fexpf(-(v < 0 ? -v : v));
        float num = v < 0 ? e : 1.0f;
        g[i] = (v * num) / (1.0f + e) * u[i];
    }
}
// fp16 bits -> float
static float h2f(u16 h) {
    u32 s = (u32)(h & 0x8000) << 16;
    u32 e = (h >> 10) & 0x1f, m = h & 0x3ff;
    u32 bits;
    if (e == 0) { // subnormal
        if (m == 0) bits = s;
        else {
            float fm = (float)m; int shift = 0;
            while ((m & 0x400) == 0 && shift < 10) { m <<= 1; shift++; }
            e = 1 - shift; m &= 0x3ff;
            bits = s | ((u32)(e + 112) << 23) | ((u32)m << 13);
        }
    } else if (e == 31) {
        bits = s | 0x7f800000u | ((u32)m << 13);
    } else {
        bits = s | ((u32)(e + 112) << 23) | ((u32)m << 13);
    }
    float f; __builtin_memcpy(&f, &bits, 4); return f;
}
// Q8_0 matvec: out[m] = sum_b (sum_i (int8 w * x)) * wscale_fp16 * 1
static void matvec_q8f32(float *out, const u8 *w, const float *x, int M, int K) {
    int nb = K / 32;
    int stride = K + nb * 2;
    for (int m = 0; m < M; m++) {
        const u8 *row = w + (u64)m * stride;
        const i8 *q = (const i8*)row;
        const u16 *sc = (const u16*)(row + K);
        float acc = 0.0f;
        for (int b = 0; b < nb; b++) {
            float dot = 0.0f;
            for (int i = 0; i < 32; i++) dot += (float)q[b*32+i] * x[b*32+i];
            acc += dot * h2f(sc[b]);
        }
        out[m] = acc;
    }
}
static void dequant_embed(float *out, int tok) {
    int dim = H->dim, nb = dim / 32, stride = dim + nb*2;
    const u8 *row = base + H->off_embed + (u64)tok*stride;
    const i8 *q = (const i8*)row;
    const u16 *sc = (const u16*)(row + dim);
    for (int b = 0; b < nb; b++)
        for (int i = 0; i < 32; i++) out[b*32+i] = (float)q[b*32+i] * h2f(sc[b]);
}

// ---- double exp / sincos (pure C, no libm) ----
#define LOG_THETA 13.815510557964274
static double dexp(double x) {
    const double log2e = 1.44269504088896340736, ln2 = 0.69314718055994530942;
    double kd = __builtin_round(x * log2e);
    double r = x - kd*ln2;
    double p = 1.0/3628800.0;
    p = p*r + 1.0/40320.0; p = p*r + 1.0/5040.0;
    p = p*r + 1.0/720.0; p = p*r + 1.0/120.0;
    p = p*r + 1.0/24.0; p = p*r + 1.0/6.0;
    p = p*r + 0.5; p = p*r + 1.0; p = p*r + 1.0;
    i64 k = (i64)kd + 1023;
    u64 bits = (u64)k << 52; double pw;
    __builtin_memcpy(&pw, &bits, 8);
    return p * pw;
}
static void dsincos(double x, double *sout, double *cout) {
    const double inv_pio2 = 0.63661977236758134308;
    const double pio2hi = 1.5707963267341256, pio2lo = 6.077100506506192e-11;
    double qd = __builtin_round(x * inv_pio2);
    i64 q = (i64)qd;
    double r = (x - qd*pio2hi) - qd*pio2lo;
    double r2 = r*r;
    double sp = -2.505210838544e-8;
    sp = sp*r2 + 2.75573192239859e-6; sp = sp*r2 - 1.984126984126984e-4;
    sp = sp*r2 + 8.333333333333333e-3; sp = sp*r2 - 0.16666666666666666;
    sp = sp*r2 + 1.0; double sr = r*sp;
    double cp = -2.7557319223986e-7;
    cp = cp*r2 + 2.48015873015873e-5; cp = cp*r2 - 1.388888888888889e-3;
    cp = cp*r2 + 0.04166666666666666; cp = cp*r2 - 0.5;
    cp = cp*r2 + 1.0; double cr = cp;
    switch ((int)(q & 3)) {
        case 0: *sout=sr; *cout=cr; break;
        case 1: *sout=cr; *cout=-sr; break;
        case 2: *sout=-sr; *cout=-cr; break;
        default: *sout=-cr; *cout=sr; break;
    }
}

// ---- RoPE split-half (compute cos/sin from scratch) ----
static void rope(float *q, int nheads, int hd, int pos) {
    int half = hd/2;
    float theta = H->rope_theta;
    for (int i = 0; i < half; i++) {
        // inv_freq[i] = theta^(-2i/hd); use exp(log(theta)*-2i/hd)
        double inv = dexp(-LOG_THETA * (2.0*(double)i)/(double)hd);
        double ang = (double)pos * inv;
        double cs, sn; dsincos(ang, &sn, &cs);
        float c = (float)cs, s = (float)sn;
        for (int h = 0; h < nheads; h++) {
            float *v = q + h*hd;
            float a = v[i], b = v[i+half];
            v[i] = a*c - b*s; v[i+half] = b*c + a*s;
        }
    }
}

// ---- forward pass at pos=0 (attention over one token => att_out = v) ----
static void forward0(int tok, float *logits) {
    int D = H->dim, HD = H->head_dim, NH = H->n_heads, NKV = H->n_kv_heads;
    int HID = H->hidden_dim, QD = NH*HD, KVD = NKV*HD;
    float *x=g_x, *h=g_h, *buf=g_buf, *q=g_q, *k=g_k, *v=g_v;
    dequant_embed(x, tok);
    for (int l = 0; l < (int)H->n_layers; l++) {
        const u8 *L = base + H->off_layers + (u64)l*H->layer_stride;
        const float *in_norm = (const float*)L;
        const float *q_norm = (const float*)(L + D*4);
        const float *k_norm = (const float*)(L + D*4 + HD*4);
        const float *post_norm = (const float*)(L + D*4 + 2*HD*4);
        // norms: in_norm(D*4) + q_norm(HD*4) + k_norm(HD*4) + post_norm(D*4)
        const u8 *mat = L + 2*D*4 + 2*HD*4;   // 8192+1024 = 9216, 64-aligned
        rmsnorm(h, x, in_norm, D, H->rms_eps);
        matvec_q8f32(q, mat, h, QD, D); mat += (QD*(D + D/32*2));
        matvec_q8f32(k, mat, h, KVD, D); mat += (KVD*(D + D/32*2));
        matvec_q8f32(v, mat, h, KVD, D); mat += (KVD*(D + D/32*2));
        // QK norm per head + RoPE
        for (int i = 0; i < NH; i++) rmsnorm(q+i*HD, q+i*HD, q_norm, HD, H->rms_eps);
        for (int i = 0; i < NKV; i++) rmsnorm(k+i*HD, k+i*HD, k_norm, HD, H->rms_eps);
        rope(q, NH, HD, 0);
        rope(k, NKV, HD, 0);
        // pos=0 attention: att_out[head] = v[head/group]
        int grp = NH / NKV;
        float *att = h; // reuse h buffer (QD floats)
        for (int i = 0; i < NH; i++)
            for (int j = 0; j < HD; j++) att[i*HD+j] = v[(i/grp)*HD+j];
        // o_proj
        float *o=g_o;
        matvec_q8f32(o, mat, att, D, QD); mat += (D*(QD + QD/32*2));
        for (int i = 0; i < D; i++) x[i] += o[i];
        // MLP
        rmsnorm(h, x, post_norm, D, H->rms_eps);
        matvec_q8f32(buf, mat, h, HID, D); mat += (HID*(D + D/32*2)); // gate
        matvec_q8f32(buf+HID, mat, h, HID, D); mat += (HID*(D + D/32*2)); // up
        silu_mul(buf, buf+HID, HID);
        float *d=g_d;
        matvec_q8f32(d, mat, buf, D, HID); mat += (D*(HID + HID/32*2));
        for (int i = 0; i < D; i++) x[i] += d[i];
    }
    rmsnorm(h, x, (const float*)(base+H->off_final_norm), D, H->rms_eps);
    matvec_q8f32(logits, base + H->off_embed, h, H->vocab_size, D);
}

void _start(void) {
    int fd = (int)OPENAT(-100, "/home/zirmythen/Code/unoqML/models/qwen3-0.6b-q8_0.asmbin", 0);
    if (fd < 0) EXIT(2);
    // read header only to get file size
    Header hdr;
    READ(fd, &hdr, 128);
    H = &hdr;
    void *m = (void*)MMAP(0, 643469504, 3 /*RW*/, 2 /*PRIVATE*/, fd, 0);
    if ((i64)m < 0) EXIT(3);
    base = (const u8*)m;
    H = (const Header*)m;
    float *logits = g_logits;
    forward0(872, logits);    // "What" token id
    WRITE(1, logits, H->vocab_size*4);
    EXIT(0);
}
