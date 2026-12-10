#!/usr/bin/env python3
"""unoq-chat.py - talk to Qwen3-0.6B running on the Arduino Uno Q.

The board runs a freestanding AArch64 ELF (no libc) that reads a prompt from
/home/arduino/prompt.txt and writes generated text to stdout. Each invocation
is one turn (no persistent KV cache between CLI calls), so expect ~20s/turn
with the 4-core build.

Usage:
  ./tools/unoq-chat.py "Explain how a CPU cache works"
  ./tools/unoq-chat.py -i                       # interactive REPL
  ./tools/unoq-chat.py --model /path/to/model   # (re)push model to board
  ./tools/unoq-chat.py --rebuild                # rebuild + push the ELF
"""
import argparse, os, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADB = os.path.join(ROOT, "tools/platform-tools/adb")
ELF = os.path.join(ROOT, "build/chat_mt.elf")
BOARD_ELF = "/home/arduino/chat_mt.elf"
BOARD_PROMPT = "/home/arduino/prompt.txt"
BOARD_MODEL = "/home/arduino/qwen3-0.6b-q8_0.asmbin"


def adb(*args, check=True, timeout=None):
    return subprocess.run([ADB, *args], capture_output=True, check=check, timeout=timeout)


def ensure_board():
    out = adb("devices").stdout.decode()
    if "device" not in out or out.count("device") < 2:
        print("error: no adb device connected", file=sys.stderr)
        sys.exit(1)
    if not os.path.exists(ELF):
        print(f"error: {ELF} missing; build with tools/a64build.sh a64/chat_mt.c build/chat_mt.elf", file=sys.stderr)
        sys.exit(1)
    # push ELF if missing or newer on host
    local_mtime = int(os.path.getmtime(ELF))
    remote = adb("shell", f"stat -c %Y {BOARD_ELF} 2>/dev/null || echo 0").stdout.decode().strip()
    if not remote.isdigit() or int(remote) < local_mtime:
        adb("push", ELF, BOARD_ELF)
        adb("shell", f"chmod +x {BOARD_ELF}")
    # push model if missing
    r = adb("shell", f"test -s {BOARD_MODEL}; echo $?").stdout.decode().strip()
    if r.strip() != "0":
        print("pushing model (~614 MB) to board ...", file=sys.stderr)
        model = os.path.join(ROOT, "models/qwen3-0.6b-q8_0.asmbin")
        adb("push", model, BOARD_MODEL)


def ask(prompt, timeout=300):
    # write prompt as raw bytes (no trailing newline)
    adb("shell", f"printf '%s' \"$1\" > {BOARD_PROMPT} 2>/dev/null || true")
    # adb shell with argument quoting is fragile; use stdin redirect via base64-free file push
    tmp = os.path.join(ROOT, "build/_prompt.txt")
    with open(tmp, "w") as f:
        f.write(prompt)
    adb("push", tmp, BOARD_PROMPT)
    t0 = time.time()
    p = subprocess.run([ADB, "shell", f"timeout {timeout} {BOARD_ELF}"],
                       capture_output=True, timeout=timeout + 10)
    out = p.stdout.decode("utf-8", "replace")
    return out, time.time() - t0


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("prompt", nargs="*", help="prompt text")
    ap.add_argument("-i", "--interactive", action="store_true", help="REPL mode")
    ap.add_argument("--rebuild", action="store_true", help="rebuild + push ELF")
    ap.add_argument("--timeout", type=int, default=300)
    a = ap.parse_args()
    ensure_board()
    if a.rebuild:
        subprocess.run(["bash", os.path.join(ROOT, "tools/a64build.sh"),
                        "a64/chat_mt.c", ELF], check=True, cwd=ROOT)
        adb("push", ELF, BOARD_ELF); adb("shell", f"chmod +x {BOARD_ELF}")
    def run(prompt):
        out, dt = ask(prompt, a.timeout)
        print(out.strip())
        print(f"\n[{dt:.1f}s]")
    if a.interactive:
        print("Uno Q chat (empty line or Ctrl-D to quit). Each turn reloads the model.")
        while True:
            try:
                prompt = input("you> ").strip()
            except EOFError:
                break
            if not prompt:
                break
            run(prompt)
    elif a.prompt:
        run(" ".join(a.prompt))
    else:
        ap.print_help()


if __name__ == "__main__":
    main()
