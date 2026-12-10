#!/usr/bin/env python3
"""unoq-repl.py - persistent multi-turn chat with the Uno Q (memory across turns).

Keeps one adb shell session with the board's freestanding REPL ELF running, so
the KV cache stays in-process. The board also auto-saves the KV to kv.bin so a
new session continues where the last one left off.

Usage:
  ./tools/unoq-repl.py          # interactive chat
  ./tools/unoq-repl.py --clear  # wipe saved conversation first
"""
import argparse, os, subprocess, sys, select, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADB = os.path.join(ROOT, "tools/platform-tools/adb")
ELF = os.path.join(ROOT, "build/repl.elf")
BOARD_ELF = "/home/arduino/repl.elf"
BOARD_MODEL = "/home/arduino/qwen3-0.6b-q8_0.asmbin"


def adb(*a, **kw):
    return subprocess.run([ADB, *a], capture_output=True, stdin=subprocess.DEVNULL, **kw)


def ensure():
    out = adb("devices").stdout.decode()
    if out.count("device") < 2:
        print("error: no board on adb", file=sys.stderr); sys.exit(1)
    adb("push", ELF, BOARD_ELF, check=True)
    adb("shell", f"chmod +x {BOARD_ELF}", check=True)
    r = adb("shell", f"test -s {BOARD_MODEL}; echo $?").stdout.decode().strip()
    if r != "0":
        print("pushing model...", file=sys.stderr)
        adb("push", os.path.join(ROOT, "models/qwen3-0.6b-q8_0.asmbin"), BOARD_MODEL, check=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--clear", action="store_true", help="delete saved kv.bin before starting")
    a = ap.parse_args()
    ensure()
    if a.clear:
        adb("shell", "rm -f /home/arduino/kv.bin")
    p = subprocess.Popen([ADB, "shell", BOARD_ELF],
                         stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                         stderr=subprocess.STDOUT, bufsize=0)
    fd = p.stdout.fileno()
    def drain(seconds):
        out = b""
        end = time.time() + seconds
        while time.time() < end:
            r,_,_ = select.select([fd],[],[],0.2)
            if r:
                d = os.read(fd, 65536)
                if not d: break
                out += d
        return out.decode("utf-8","replace")
    banner = drain(3.0)
    print(banner, end="", flush=True)
    # Read all host-side lines up front so piped input cannot be lost to
    # read-ahead buffering, then feed them to the board one at a time.
    lines = sys.stdin.read().splitlines()
    try:
        for line in lines:
            line = line.strip()
            if not line: continue
            if line.lower() in ("quit","exit","/quit"):
                break
            sys.stdout.write("you> " + line + "\n"); sys.stdout.flush()
            p.stdin.write((line + "\n").encode()); p.stdin.flush()
            # stream until the next '> ' prompt appears after some output
            buf = ""; got = False; deadline = time.time() + 300
            while time.time() < deadline:
                r,_,_ = select.select([fd],[],[],0.3)
                if not r:
                    if p.poll() is not None: break
                    continue
                d = os.read(fd, 65536)
                if not d: break
                txt = d.decode("utf-8","replace")
                buf += txt
                sys.stdout.write(txt); sys.stdout.flush()
                if len(buf.strip()) > 2: got = True
                if got and buf.endswith("> "):
                    break
            else:
                print("\n[timeout]")
            if p.poll() is not None: break
    except (EOFError, KeyboardInterrupt):
        pass
    finally:
        try: p.stdin.close()
        except Exception: pass
        p.terminate()
        try: p.wait(timeout=5)
        except Exception: pass

if __name__ == "__main__":
    main()
