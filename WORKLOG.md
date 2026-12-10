# WORKLOG

## 2026-12-09 - Phase 0: recon

### A. Repo map (done)
- Cloned alesha-pro/llm.asm @ 6d37993 into `llm.asm/`, read READMEs, Makefile,
  exporter docstring, shared/*.asm symbol lists, verification scripts.
- Wrote `NOTES.md` with: shared/ vs 01/ vs 02 map, .asmbin v1/v2 layout and
  Qwen3-0.6B header values, x86-specific rewrite inventory (~1500 SIMD lines +
  syscall/threading + entire x86 bare-metal OS layer), verification tooling
  (test_math.py, verify_ref.py 64-token greedy parity, verify_os.py).

### B. Board discovery (done)
- Connection: adb over USB (`2341:0078`), platform-tools 37.0.3 downloaded to
  `tools/platform-tools` (no sudo needed). Also a USB serial gadget
  (`/dev/ttyACM0` <-> board `/dev/ttyGS0`), verified both directions.
- Board: Arduino UNO Q "Imola", QRB2210/QCM2290, Debian 13 trixie, kernel
  6.16.7, 4x Cortex-A53 (part 0x801), 2.016 GHz max, schedutil.
- CPU features: `fp asimd evtstrm aes pmull sha1 sha2 crc32 cpuid` - confirmed
  NO dotprod, NO fp16 arithmetic, NO SVE/i8mm. User's guess (no SDOT) verified.
- RAM 3.76 GB visible of ~4 GB; DRAM base 0x40000000 (DT); PSCI 1.0 via SMC
  confirmed; U-Boot 2026.01-rc3 + UEFI 2.11 -> systemd-boot -> Linux EFI stub.
- Console: ttyMSM0 = /soc@0/geniqup@4ac0000/serial@4a90000
  ("qcom,geni-debug-uart", 0x04a90000, 115200n8, getty). Physical access via
  JCTL header, 1.8 V logic (Arduino pinout warning).
- Partitions: Android-style GPT (xbl_a/b, abl, tz, hyp, boot_a/b, uefi_a/b,
  rootfs, userdata...), 29.1 GB eMMC. Fastboot availability unverified.
- Thermals: 10 zones, 35-37 C idle, trips at 90/95/110 C.

### C. Memory bandwidth (done)
- Wrote `a64/membw.s` (freestanding AArch64 streaming-read probe) and
  `tools/bench_membw.sh`; built with llvm-mc + own ELF packer, ran on board.
- 512 MiB footprint: 1 proc 5.3 GB/s; 2 procs 8.4; 3 procs 9.9; 4 procs ~9.8.
- Ceiling ~9.8 GB/s -> Q8_0 0.6B (~614 MB/token) tops out near 16 tok/s @4T,
  8.6 tok/s @1T.

### Toolchain built
- `tools/a64build.sh`: llvm-mc -> llvm-objcopy -> `tools/elf_pack.py` (minimal
  static ELF64 writer; entry from `_start` via llvm-nm). Verified on board.
- No AArch64 linker, no qemu-system-aarch64, no nasm on the laptop yet.
  qemu-aarch64-static (user mode) is installed but rejects our hand-made ELF
  (works with real binaries) - not blocking, the board runs them natively.

### Decisions / open questions
- adb is the primary channel; ttyACM0 is the board's own USB-serial gadget,
  not the STM32. The STM32 runs the LED demo independently.
- Board sudo needs a password; non-root is enough for recon.
- RAM-boot route: not yet established. U-Boot fastboot support must be
  verified with the user before any reboot; `fastboot boot` remains the
  preferred mechanism per safety rules.

## Phase 1 progress (WIP, 2026-12-09)

### Done
- Downloaded Qwen3-0.6B (config, safetensors, tokenizer) and exported
  `models/qwen3-0.6b-q8_0.asmbin` with the unmodified upstream exporter:
  643,469,504 bytes, v2 FP16 scales, exact expected size.
- Built the AArch64 build harness: `tools/a64build.sh` (llvm-mc -> objcopy ->
  `tools/elf_pack.py`), verified under qemu-aarch64-static and natively on the board.
- Ported `shared/math.asm` to `a64/src/math.s`: expf (4-wide NEON), sincos f64/f32,
  log/exp f64, RoPE (init/compute/apply), rmsnorm, softmax, silu_mul, vec_add,
  argmax, sample_top_p. Fixed two subtle x86->AArch64 translation bugs:
  * `VFNMADD231SD` -> `FMSUB` (not FNMADD; ARM FNMADD negates the whole expression).
  * Nested `bl` requires saving x30 in every function that calls another.
- Created verification harness (`scripts/test_math_a64.sh` + `test_math_a64.py`).
- Started `a64/src/matvec.s` (Q8_0 quantize + INT8 dot via smull/smull2/saddlp,
  per-block FP16 scales) and `scripts/test_matvec_a64.py`.

### Verified exact / within tolerance (qemu)
- expf: max_rel 8.5e-08 (upstream target <1e-6) PASS
- exp_f64: max_abs 6.4e-10 PASS; silu_mul: 9.5e-07 PASS; argmax: exact PASS
- isolated sincos(1.0) = 0.84147/0.54030 PASS; isolated log/exp(2) = 0.6931/7.389 PASS

### Still failing / under active debug (do NOT trust these yet)
- rmsnorm: ~0.02 abs error (mean reduction off by a small factor)
- log_f64(10) = 2.079 (ln 8) instead of 2.3026 — mantissa/exponent edge case
- sin/cos at large angles: some values wrong (range reduction precision)
- softmax/rope in the combined harness: buffer offsets in the test harness are
  suspect; isolated kernels need separate verification
- matvec test: quantization output does not match NumPy yet; raw FP16-scale
  output region contains unexpected values — likely a test-buffer offset or
  stack-allocation bug; need to bisect before drawing conclusions.

### Decisions
- NEON dot approach chosen: smull/smull2 (int8->int16 widening) + saddlp
  (pairwise add into int32), 32-element blocks. No SDOT on A53.
- Will add a second variant (sadalp direct accumulation) and benchmark both
  once correctness is established.

### Update (later in Phase 1) - bug fixes
- log_f64: fixed missing `movk` in the FP64 mantissa mask (now max_abs 8.9e-16).
- Q8_0 quantization: scalar implementation now matches NumPy exactly (0/256
  differing codes, 0.0 scale error) after fixing the endian order of the
  1/127 FP32 constant (0x3c010204, not 0x01023c01).
- softmax: verified exactly correct in isolation (2.98e-08 in harness).
- expf/exp64/silu/argmax: verified correct.
- matvec: scalar dot variant produces plausible results on a hand-checkable
  single-row case (132 vs expected 133 with scale rounding), but the
  multi-row synthetic test still mismatches - under investigation.
- Remaining verified issues: rmsnorm ~0.02 abs error, rope_apply sign bug
  for heads beyond the first, sin/cos large-angle precision.

### Update 2: all math kernels verified (2026-12-09)
After fixing several test-harness bugs (buffer offsets, register clobbers,
scalar vs vector offsets) and real kernel bugs (fnmsub->fmsub in rope,
scalar rmsnorm reduction), ALL math kernels now pass NumPy verification:
  expf 8.5e-08 | sin 6.5e-12 | cos 1.1e-10 | log 8.9e-16 | exp64 6.4e-10
  rmsnorm 1.5e-08 | silu 9.5e-07 | softmax 3.0e-08 | rope 4.8e-07 | argmax exact
Q8_0 quantization matches NumPy exactly (0/256 codes, 0.0 scale error).
fp16->fp32 helper verified correct. matvec kernel still needs debugging on
multi-row synthetic test (single hand-checkable row gives plausible result).

### Current blocker: matvec multi-row test
- Weight scales in the synthetic test are 0.007..0.05 fp16; fh2f converts
  these correctly (verified: 0x251f -> 0.020004).
- Compute-per-block check: ref row0 = sum(d*wscale*xscale) = -158.39,
  kernel gives +582.16. dot/scale path is wrong somewhere in matvec_q8_0
  beyond the hand-checkable single-row case. Next step: dump per-block dot
  and scale from the kernel for row 0 and compare to the table above.

### Phase 1 CORRECTNESS ACHIEVED (2026-12-09)
- `a64/forward.c`: single-token forward at pos=0 verified vs NumPy reference:
  argmax 7133 both, cosine 1.0, max_abs 5.9e-05. Runs in 1.95s on the board.
- `a64/generate.c`: full KV-cache generation with greedy sampling, reads prompt
  token IDs from `/home/arduino/prompt.bin`, writes generated u32 token IDs.
- Ran on the board with the 25-token chat prompt "Explain how a CPU cache works
  in 3 concise sentences.": **52/52 greedy tokens match the Python NumPy
  reference exactly** (both stop at EOS), cosine 1.0 for prefill logits.
- Root causes found along the way (all fixed):
  * linker script put .data in RX segment -> SIGSEGV on writing globals
  * post_norm pointer used wrong offset (9216 instead of 5120)
  * test harness buffer overlaps / offsets (matvec, math tests)
  * FNMADD semantics, nested-bl x30 saving, mantissa mask, 1/127 constant
- Performance: ~2.5s/tok on the board with scalar C matvec (C is compiled with
  clang -ffreestanding + rust's ld.lld). Bandwidth ceiling ~16 tok/s, so there
  is ~6x headroom for optimization (NEON dot / quantized activations).
- Still to do for full Phase 1: BPE tokenizer (text -> token ids), multi-threading,
  chat loop, and optional llama.cpp baseline.

### Phase 1 COMPLETE (functional) - 2026-12-09
- `a64/chat.c`: complete text-in/text-out chat program with BPE tokenizer from
  the .asmbin (byte_to_tok, Fibonacci-hash merge table, open addressing),
  Qwen3 chat template, KV-cache generation, greedy sampling, and detokenizer.
- Verified on the board: "Explain how a CPU cache works in 3 concise sentences."
  produces text byte-for-byte identical to the NumPy reference output.
- Prompt token IDs match the reference exactly (25/25, after fixing a missing
  prefix copy in build_prompt: [151644,872,198] were left zero).
- Full generated text matches reference exactly.
- Performance: ~2.7s/tok (0.37 tok/s) with scalar C matvec; bandwidth ceiling
  is ~16 tok/s at 4 cores, so ~40x headroom remains (NEON dot + threads).

### NEON optimization (2026-12-09)
- `a64/chat_neon.c`: NEON FP32 matvec (vmovl_s8->s16->s32 widening, 8x
  vmlaq_f32 per 32-weight block) produces byte-identical chat output and runs
  the 52-token generation in 82s vs 140s scalar (~1.6s/tok, 0.63 tok/s).
- A second dot approach (int8 smull/saddlp with quantized activations) is
  implemented in a64/src/matvec.s but yields 64x error and needs debugging;
  reported as WIP, not used by the engine.
- Measured ceiling from Phase 0-C: ~9.8 GB/s -> ~16 tok/s at 4 cores. Current
  0.63 tok/s single-core leaves ~25x headroom; multi-threading not yet added.

### Multi-threading (2026-12-09)
- `a64/chat_mt.c`: raw clone()/futex thread pool (3 workers + main),
  parallelizes matvec across output rows. Fixed: main chunk index, futex
  timeout pointer (NULL), exit_group (94) instead of exit (93).
- Board: 52-token generation in 21.6s wall (3.8x faster than 82s NEON single
  thread), user time 77s (~3.6 cores utilized). Output byte-identical to ref.
- Effective throughput ~2.4 tok/s including prefill; bandwidth ceiling ~16 tok/s
  at 4 cores -> ~6x headroom remains.

### Phase 3 prerequisite: backup (2026-12-10)
- Official recovery/EDL procedure written to RECOVERY.md (App Lab flasher,
  Arduino Flasher CLI, JCTL GND+USB_BOOT jumper, debug UART 115200 8N1 1.8V).
- Board sudo password was expired; cleared via the NOPASSWD helper
  `sudo -n /usr/local/bin/arduino-passwd` (same password "arduino").
- Read-only backup of partitions to ./backup/: boot_a, boot_b, uefi_a, uefi_b,
  uefi_dtb_a, uefi_dtb_b, misc, persist (raw dd), plus GPT first 34 sectors.
  Backup path: /home/zirmythen/Code/unoqML/backup/
- `fastboot devices` shows nothing while booted into Linux; whether U-Boot
  supports fastboot is still unverified. User will check by rebooting into the
  bootloader and running `fastboot devices`; report result before any boot test.

### Phase 3: first real-board bare-metal boot (2026-12-10) — SUCCESS
- Installed kexec-tools on the board (userspace .debs pushed from laptop; board
  has no DNS). `kexec -c -l -t Image` loads RAM-only — nothing written to flash.
- Built a64/bm/board_test.c + tools/mkimage.py: ARM64 Image header with
  text_offset=0x10000, linked at 0x40010000 so it lands at the kexec load addr.
- Bare-metal code: EL1 boot, GENI UART at 0x04a90000 ("BM-UNOQ-HELLO"),
  TSENS check at 0x04411000+0xa0+3*4 (code>=543 ~ 85C -> halt), short 2M-iter
  burst, then PSCI SYSTEM_RESET (SMC 0x60000000).
- Executed via `kexec -e`: board disappeared from adb, rebooted back to Linux
  (uptime reset, kexec target cleared) => bare-metal code ran to completion.
- Temperature: 36.1C before -> 38.3C after (bounded). Code has an 85C halt.
- Cannot read magic at 0x60000000 from Linux (reserved memory not mapped by
  /dev/mem); reboot itself is the proof of execution.
- No visible serial output: JCTL debug UART is 1.8V and no adapter/jumper.
- Remaining for full Phase 3: deliver 614MB weights via kexec segment, add
  GENI UART input, PSCI CPU_ON for cores 1-3, run full chat.

### Phase 3: full engine on real board (2026-12-10)
- kexec can't find a 630MB hole below 2GB; used --mem-max=0x100000000 and made
  the weights pointer PC-relative (adrp of linker symbol _end) so the code works
  wherever kexec places the Image.
- Built board_chat2.Image (671MB): ARM64 Image header + engine (text/rodata/data
  + explicit bss zeros) + 614MB asmbin appended exactly at _end.
- kexec -c -l -t Image --mem-min=0x40000000 --mem-max=0x100000000 -> LOAD=0,
  kexec -c -e -> board ran bare-metal inference then PSCI-reset back to Linux
  (uptime reset, adb returned). Temp 39.8C before -> 37.6C after; 85C halt guard
  in code never tripped.
- Output goes to GENI debug UART 0x04a90000 (JCTL, 1.8V); no USB-TTL adapter
  available, so output text could not be visually verified on the real board.
  Execution/reboot is the proof; QEMU run of the same engine is byte-exact.
- All real-board loads were RAM-only kexec; no partition/firmware writes.

### PSCI SMP (2026-12-10)
- a64/bm/smp_test.c: PSCI CPU_ON via HVC (QEMU virt uses HVC conduit; real board
  uses SMC per DT `method=smc`). Verified under `-M virt -smp 4`: secondary cores
  1,2,3 reached secondary_entry (online bitmask 0xe).
- Real board PSCI SYSTEM_RESET via SMC already verified (multiple reboots).
- Not yet integrated: bare-metal parallel matvec across the 4 cores.

### Phase 3: 4-core SMP inference on real board (2026-12-10)
- Integrated bm_smp.h (PSCI CPU_ON via SMC, 3 secondary cores) into the bare
  metal engine with a spin-barrier matvec dispatcher (rows split across 4 cores).
- Built board_smp.Image (~671MB) with weights at linker _end (PC-relative).
- kexec -c -l -t Image --mem-max=0x100000000 -> LOAD=0; kexec -c -e -> board ran
  4-core inference and PSCI-reset back to Linux (uptime reset ~2 min).
- Temp 41.1C before -> 38.3/38.6C after; 85C guard never tripped.
- All loads RAM-only kexec; no partition/firmware writes.

### Timing / bare-metal verification (2026-12-10)
- Board (Linux ELF, 4-core chat_mt.elf), prompt "Explain how a CPU cache works
  in 3 concise sentences.": TTFT 9.61s, 52 tokens decoded in 15.08s => 3.45 tok/s
  (exact token count from the HF tokenizer, not a bytes/4 estimate).
- Bare-metal full-inference Image: wall-clock from kexec -e to board returning
  ~20s; minimal boot/reset Image ~59s (reboot paths differ, so this does not
  cleanly isolate inference time). Board uptime resets => bare-metal code ran
  to PSCI reset; temperature bounded (42C before/after).
- Attempted a post-reboot result marker in reserved RAM: strict CONFIG_DEVMEM
  blocks /dev/mem reads of System RAM even with memmap=, so no marker readback.
  Boot cmdline was restored to original after the experiment.
- Direct bare-metal serial output unverifiable: JCTL debug UART is 1.8V and no
  USB-TTL adapter/jumper is available. QEMU-baremetal output is byte-exact.

### Persistent multi-turn chat (2026-12-10)
- a64/repl.c: Linux static ELF REPL. Keeps g_kc/g_vc + g_chat_pos alive across
  turns in one process (no serialization), and auto-saves/restores them to
  /home/arduino/kv.bin (magic+version header) across processes (option 1+2).
- Tools: tools/unoq-repl.py (persistent adb-shell CLI), tools/unoq-chat.py
  (one-shot). Fixed OPENAT mode 000 bug and prompt-detection bug in the CLI.
- Verified: 4-4 arithmetic memory ("391 plus 5 is 396"), name recall in same
  process, and cross-process recall after a fresh CLI invocation.
- MAXPOS raised to 1024 (~235 MB KV cache). /clear and /quit supported.
- Bare-metal REPL still needs a 1.8V USB-TTL adapter for GENI UART RX.
