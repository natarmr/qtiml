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
