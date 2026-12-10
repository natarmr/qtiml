# unoqML — Qwen3-0.6B on an Arduino Uno Q

## Objective

Port [alesha-pro/llm.asm](https://github.com/alesha-pro/llm.asm) (MIT) from
x86-64 to AArch64 and run **Qwen3-0.6B Q8_0** on the **Arduino Uno Q**
(QRB2210, quad Cortex-A53, 4 GB RAM), ultimately chatting from bare metal over
the debug serial port.

**Inspiration:** the upstream project runs a 35B model with zero Linux, zero
CUDA and zero libc on x86-64 — we wanted to see whether the same ideas work on
a small ARM board.

## Findings

Single-token logits match the NumPy reference (cosine 1.0); 52/52 greedy tokens
are exact and the generated text is byte-identical. Bare-metal execution works
at EL1 under QEMU Cortex-A53 and on the real board via RAM-only `kexec` with a
PSCI reset, with temperature held bounded by an 85 °C halt in the code.

| Metric | Result |
|---|---|
| TTFT (prompt → first token) | ≈ 9.6 s |
| Decode throughput (4 cores) | ≈ 3.45 tok/s (52 tokens in 15.1 s) |
| Memory bandwidth ceiling | ≈ 9.8 GB/s → ≈ 16 tok/s |
| Greedy token parity | 52/52 exact vs NumPy reference |
| Logit cosine similarity | 1.0000 |

Numbers were taken with [tools/measure.py](tools/measure.py); chat through
[tools/unoq-repl.py](tools/unoq-repl.py) (persistent memory across turns) or
[tools/unoq-chat.py](tools/unoq-chat.py) (one-shot).

## Documentation

- [NOTES.md](NOTES.md) — upstream code map, `.asmbin` format, x86→AArch64 rewrite inventory.
- [board_facts.md](board_facts.md) — measured CPU features, DRAM, thermals and bandwidth.
- [RECOVERY.md](RECOVERY.md) — official Arduino restore/EDL procedure used before touching the board.
- [WORKLOG.md](WORKLOG.md) — every command, result and decision.

## Code

- [a64/](a64/) — freestanding Linux programs: math kernels, Q8_0 matvec, BPE tokenizer, KV-cache chat ([repl.c](a64/repl.c)), and correctness/bandwidth tests.
- [a64/bm/](a64/bm/) — bare-metal boot, MMU/caches, PSCI core bring-up and GENI UART.
- [tools/unoq-chat.py](tools/unoq-chat.py) and [tools/unoq-repl.py](tools/unoq-repl.py) — one-shot and persistent chat CLIs; [tools/measure.py](tools/measure.py) measures TTFT/TPS.
- [tools/a64build.sh](tools/a64build.sh) and [tools/mkimage.py](tools/mkimage.py) — build the ELF and the kexec image; [tools/backup_board.sh](tools/backup_board.sh) backs up board partitions.
