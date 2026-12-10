#!/usr/bin/env python3
"""Measure bare-metal boot+run time: wall clock from kexec -e to adb returning."""
import os, subprocess, sys, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADB = os.path.join(ROOT, "tools/platform-tools/adb")
PW = "arduino\n"
IMAGE = sys.argv[1] if len(sys.argv) > 1 else "/home/arduino/board_test.elf.Image"

def sudo(*args):
    return subprocess.run([ADB, "shell", f"printf '{PW.strip()}' | sudo -S -p '' {' '.join(args)}"],
                          capture_output=True, timeout=300)

for f in [IMAGE]:
    print(f"loading {f} ...")
    r = sudo("kexec", "-c", "-l", "-t", "Image", "--mem-min=0x40000000",
             "--mem-max=0x100000000", f)
    if r.returncode:
        print("load failed:", r.stdout.decode(), r.stderr.decode()); sys.exit(1)
    t0 = time.time()
    sudo("kexec", "-c", "-e")
    # poll adb until board returns
    while time.time() - t0 < 600:
        time.sleep(1)
        p = subprocess.run([ADB, "shell", "echo OK"], capture_output=True, timeout=5)
        if p.returncode == 0 and b"OK" in p.stdout:
            dt = time.time() - t0
            print(f"{f}: bare-metal run+reboot = {dt:.1f}s")
            break
    else:
        print(f"{f}: board did not return within 600s")
