# unoqML — Qwen3-0.6B on an Arduino Uno Q, from Linux down to bare metal

## Objective

Port [alesha-pro/llm.asm](https://github.com/alesha-pro/llm.asm) (MIT) from
x86-64 to AArch64 and run **Qwen3-0.6B Q8_0** on the **Arduino Uno Q**
(QRB2210, quad Cortex-A53, 4 GB RAM). We go in stages, verifying each before
the next: a freestanding Linux ELF, a bare-metal QEMU boot, then the real board
without Linux. The end goal is a bare-metal program that chats over the debug
serial port.

**Inspiration:** the upstream project's claim of running a 35B model with zero
Linux, zero CUDA and zero libc on x86-64 — we asked whether the same ideas work
on a small ARM board.

## What's here

| Stage | Status | Docs / code |
|---|---|---|
| 0. Recon | done | [NOTES.md](NOTES.md) (upstream map, `.asmbin` format, x86→A64 rewrite inventory), [board_facts.md](board_facts.md) (measured CPU/DRAM/thermal/bandwidth) |
| 1. Linux ELF | done | [a64/](a64/) (math, Q8_0 matvec, BPE, KV cache, perf tests), [tools/unoq-chat.py](tools/unoq-chat.py), [tools/unoq-repl.py](tools/unoq-repl.py) (persistent chat), [tools/measure.py](tools/measure.py) (TTFT/TPS) |
| 2. QEMU bare metal | done | [a64/bm/](a64/bm/) (EL1 boot, MMU/cache, PSCI SMP, GENI UART) |
| 3. Real board | partial | [RECOVERY.md](RECOVERY.md) (official EDL/restore), [tools/backup_board.sh](tools/backup_board.sh), [tools/mkimage.py](tools/mkimage.py) (kexec RAM-only boot) |

Everything real-board is loaded via `kexec` (RAM-only) — nothing flashed. All
commands, results and decisions are in [WORKLOG.md](WORKLOG.md).

## Headline results

- Single-token logits match the NumPy reference (cosine 1.0); 52/52 greedy
  tokens exact; generated text byte-identical.
- Board: TTFT ≈ 9.6 s, ≈ 3.45 tok/s (4 cores); bandwidth ceiling ≈ 16 tok/s.
- Bare-metal boot verified at EL1 on QEMU Cortex-A53 and on the real board via
  kexec + PSCI reset, with temperature kept bounded (85 °C halt in code).

## Caveats

- The chat CLI runs under Debian Linux on the board, not bare metal. A truly
  bare-metal chat needs a 1.8 V USB-TTL adapter on the JCTL debug UART for input.
- Weights, model downloads, qemu and backups are gitignored; use the scripts to
  regenerate/fetch them.
