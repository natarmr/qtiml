# NOTES.md - llm.asm -> AArch64 port map

Upstream: https://github.com/alesha-pro/llm.asm (MIT), pinned at commit
`6d3799356f1eea22c7e28828761a3c5d2a20ea40`.

## 1. Layout of the parts we port

### shared/ - the ISA-independent-looking core (actually heavily x86 SIMD)
| File | Lines | Exports | What it does |
|---|---:|---|---|
| math.asm | 1531 | `fast_expf_avx2`, `fast_sincosf`, `init_rope_freqs`, `compute_rope_cs`, `rope_apply_avx2`, `rmsnorm_avx2`, `softmax_avx2`, `silu_mul_avx2`, `vec_add_avx2`, `sigmoid_mul_avx2`, `scale_f32_avx2`, `argmax_f32`, `sample_top_p`, plus scalar `fast_expf_scalar`, `fast_sincos_f64`, `log_f64`, `exp_f64` | exp/sin/cos approximations, RMSNorm, RoPE, softmax, SiLU, sampling |
| matmul.asm | 2069 | `quantize_x_q8_0`, `matmul_q8_0_range`, `matmul_q8_0_batch_range`, `matmul_q4_0_range`, `matmul_q4k_range`, `dequant_row_q8_0`, `dot_f32_avx2`, `saxpy_f32_avx2` | Q8_0 GEMV/GEMM, 4-row kernel, Q4 variants |
| matmul_sse2.asm | 630 | SSE2 baseline of the same | used only for `SSE2=1` OS build |
| transformer.asm | 3732 | `model_init`, `model_free`, `transformer_forward`, `transformer_prefill`, `gqa_attn_range`, `kv_reserve`, `kv_trim`, `deltanet_heads_range` | .asmbin loader, forward pass, KV cache, GQA attention |
| tokenizer.asm | 414 | `tok_encode_bpe`, `tok_build_chat_prompt`, `tok_write_stdout` | BPE encode + chat template |
| pretok.asm | 390 | `pretok_next` | Qwen regex pre-tokenizer |
| threads.asm | 969 | `tp_init`, `tp_shutdown`, `tp_matmul_q8_0`, `tp_gqa_attn` | zero-libc thread pool (clone + futex) |
| syscalls.asm | 424 | `sys_openat_ro/wr`, `sys_close`, `sys_fstat`, `sys_mmap_file/anon`, `sys_munmap`, `sys_write_all`, `sys_clock_ns`, `sys_exit_group`, `sys_detect_cpus`, `str_len`, `str_eq`, `parse_u64`, `parse_f32`, `write_*` | thin Linux syscall wrappers |
| ctxshift.asm | 305 | `cs_note_turn`, `cs_shift`, ... | KV-cache context shifting |
| isa.inc | 131 | macros `VFMADD231PS`, `CVTPH2PS4`, `PMOVSXBD8`, ... | AVX2/FMA/F16C vs AVX1 selection |
| constants.inc | 362 | `.asmbin` header offsets, model constants | |
| unicode.inc | 221 | generated Unicode tables | |
| usb/ (xhci, usb2ps2) | ~1300 | xHCI + HID | x86 PCI/USB only; not needed on the Uno Q |

### 01-qwen3-inference/ - Linux ELF front end
`main.asm` (1218 lines): `_start`, CLI parsing, mmap of the model, generation loop,
`--chat` REPL, sampling. Linked with the shared objects into one static ELF.
Tests: `test_math.asm` (239), `test_q8r.asm` (187), `test_q4.asm` (199).

### 02-baremetal-os/ - Multiboot 1 bare-metal OS
| File | Lines | Role |
|---|---:|---|
| boot.asm | 689 | Multiboot 1 entry, 16->32->64-bit long mode, 2 MiB huge-page identity map 0..4 GiB, IDT, CPUID check |
| kernel.asm | 3015 | console, command loop, chat sessions, generation loop |
| runtime.asm | 767 | zero-copy model binding, scratch arena, paged KV pool |
| smp.asm | 1048 | ACPI MADT parse, APIC INIT-SIPI-SIPI trampoline at 0x8000, SMP barriers |
| drivers.asm | 1126 | COM1 0x3F8, PS/2, VGA text, PIT, ACPI poweroff |
| cpupm.asm | 943 | CPU frequency/PM (APERF/MPERF, MSRs) |
| fbcon.asm | 322 | UEFI GOP framebuffer console |
| uefi_loader.asm | 1600 | UEFI handoff path |
| linker.ld | 57 | |
Not used by us: fbcon/UEFI/xHCI/cpupm (the Uno Q path will be PSCI + GENI UART + device tree).

## 2. `.asmbin` format (v1/v2, from `scripts/export_weights.py` docstring)

- 128-byte header: magic `"ASML"`, u32 version (1 = FP32 block scales, 2 = FP16
  scales `HDR_FLAG_FP16_SCALES`), u32 dims (`dim, hidden_dim, n_layers, n_heads,
  n_kv_heads, head_dim, vocab_size, max_seq_len`), f32 `rms_norm_eps`, f32
  `rope_theta`, u32 EOS1/EOS2, u32 hash-table mask, u32 flags, then u64 section
  offsets: tokenizer, embed, layers, layer stride, final norm, file size,
  lm_head (112, 0 = tied).
- All sections/matrices/rows 64-byte aligned, directly `mmap()`-able.
- Weights are "per-row split Q8_0": each row `[K int8 in -127..127][K/32 scales]`
  (fp16 in v2, fp32 in v1); stride `K + K/16` (v2) or `K + K/8` (v1).
- Tokenizer section: `byte_to_tok[256]`, `tok_offsets[vocab+1]`, UTF-8 bytes
  pool, 524288-slot open-addressing merge table.

Qwen3-0.6B header values (README + constants.inc):
`dim=1024, hidden_dim=3072, n_layers=28, n_heads=16, n_kv_heads=8, head_dim=128,
vocab_size=151936, max_seq_len=4096, rms_norm_eps=1e-6, rope_theta=1e6,
EOS=151645/151643`; tied embeddings; v2 file = 643,469,504 B (613.66 MiB).

## 3. x86-specific surface to rewrite (approx.)

SIMD lines per file (count of lines starting with a vector/legacy SIMD mnemonic):
`matmul.asm` 659, `math.asm` 514, `transformer.asm` 318, `matmul_sse2.asm` 172,
`threads.asm` 75, `syscalls.asm` 46, `tokenizer.asm` 36, `ctxshift.asm` 24,
`pretok.asm` 12; bare-metal: `kernel.asm` 143, `uefi_loader.asm` 116,
`drivers.asm` 115, `runtime.asm` 66, `smp.asm` 63, `cpupm.asm` 53, `boot.asm` 50.

By category:
1. **AVX2/FMA/F16C integer+float kernels** (math, matmul, transformer): SSE/AVX
   registers -> NEON `v0-v31`, `vfmadd231ps` -> `fmla`, `vpmaddubsw`+`vpmaddwd`
   -> `smull/smlal/sadalp` (no SDOT on A53). Big job, ~1500 lines total.
2. **`syscall` wrappers** (`syscalls.asm`): x86-64 `syscall` (nr in rax, args
   rdi/rsi/rdx/r10/r8/r9) -> AArch64 `svc #0` (nr in x8, args x0-x5); syscall
   numbers differ (mmap 9 both, openat 257 vs 56, clone 56 vs 220, futex same 98...).
3. **Threads** (`threads.asm`): `clone` + `futex` ABI differences, stack setup,
   `sched_getaffinity`, TLS-free design should map well.
4. **Bare-metal OS**: Multiboot/BIOS/VGA/COM1 port I/O/PS2/ACPI/APIC/xHCI/UEFI ->
   AArch64 boot protocol, PSCI, GIC, GENI UART, device tree. This is essentially
   a rewrite of `boot/smp/drivers/cpupm` (~3800 lines of x86-only OS code), while
   `kernel.asm`/`runtime.asm` console/arena logic is portable after driver swaps.
5. **RDTSC timing** -> `cntvct_el0`; CPUID feature checks -> ARM ID registers
   (`ID_AA64ISAR0_EL1`, `MIDR_EL1`).

Note: the upstream ecosystem already lists external AArch64 ports of Phase 01
(`jpr5/llm.asm`, `sapotero/llm.asm-macos`) - worth reading for NEON ideas, but
this port is being written from the x86 source.

## 4. Verification tooling

- `scripts/test_math.py build/test_math` - NumPy vs the asm math/matmul kernels
  (exp, sincos, RMSNorm, SiLU, Q8_0 matmul v1/v2 scales; per-kernel max-error
  table in `01-qwen3-inference/README.md`).
- `scripts/verify_ref.py` - independent NumPy `.asmbin` reference plus harness:
  decodes the same prompt, runs greedy generation, and compares logits
  (`max_abs_diff`, `mean_abs_diff`, cosine similarity) and generated token ids
  against (a) PyTorch FP32 Qwen3-0.6B (`--ref-dir/--compare-pt`) and (b) the asm
  binary (`--compare-asm build/asm-llm`). Default 64 generated tokens, greedy
  (`do_sample=False`); the "64/64" claim means all 64 greedily chosen ids match.
- `scripts/verify_os.py` - boots the bare-metal OS under QEMU, feeds 5 prompts,
  compares prompt tokens, generated tokens and raw bytes against Phase 1.
- Others: `test_q4.py`, `test_q8r.py`, `test_pretok.py` (vs HF tokenizers),
  `test_inference_cli.py`, `test_cpu_check.py`, `test_model_check*.py`,
  `diff_taps.py`, `eval_quant.py`, `ci_bench.py`, `check_isa.py` (objdump scan).

## 5. Big open questions for the port

- NEON INT8 dot product without SDOT: `smull+smlal` vs `sadalp` vs widening
  pairwise; benchmark all.
- Memory bandwidth ceiling on the Uno Q: to be measured (Phase 0-C).
- Weight delivery on the real board: 614 MiB blob must fit in RAM next to the
  kernel; `fastboot boot` initrd limit? To be checked in Phase 0-B.

## 6. Board facts (Phase 0-B/C, measured 2026-12-09)

- Arduino UNO Q "Imola" (QRB2210/QCM2290), Debian 13, kernel 6.16.7.
- 4x Cortex-A53 2.016 GHz, features `fp asimd ... crc32 cpuid`: **no SDOT**,
  no fp16 arithmetic. PSCI 1.0 (SMC).
- 3.76 GB RAM visible, DRAM base 0x40000000.
- Measured streaming-read bandwidth: **~9.8 GB/s aggregate** (4 procs),
  5.3 GB/s single core. -> Q8_0 0.6B theoretical ceiling ~16 tok/s at 4T.
- Debug UART: GENI at 0x04a90000, 115200n8, JCTL header 1.8 V.
- Full details in `board_facts.md`.
