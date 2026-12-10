#!/usr/bin/env python3
"""Measure TTFT and TPS for the board's chat ELF by streaming stdout."""
import os, subprocess, sys, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADB = os.path.join(ROOT, "tools/platform-tools/adb")
ELF = "/home/arduino/chat_mt.elf"
PROMPT = sys.argv[1] if len(sys.argv) > 1 else "Explain how a CPU cache works in 3 concise sentences."
tmp = os.path.join(ROOT, "build/_prompt.txt")
open(tmp, "w").write(PROMPT)
subprocess.run([ADB, "push", tmp, "/home/arduino/prompt.txt"], capture_output=True, check=True)
t0 = time.time()
p = subprocess.Popen([ADB, "shell", f"timeout 300 {ELF}"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
first = None
data = b""
while True:
    chunk = p.stdout.read(1)
    if not chunk:
        break
    data += chunk
    if first is None:
        first = time.time()
p.wait()
t1 = time.time()
text = data.decode("utf-8", "replace")
print(text.strip())
ttft = (first - t0) if first else 0
gen = t1 - (first or t0)
# token estimate: Qwen3 BPE ~4 bytes/token for English text
chars = len(text.strip())
toks = max(1, chars / 4)
print(f"\nTTFT={ttft:.2f}s  decode={gen:.2f}s  ~{toks/gen:.2f} tok/s (est from {chars} chars)")
