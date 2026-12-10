#!/usr/bin/env python3
"""Resolve and download kexec-tools + deps (arm64 Debian trixie) into build/debs/."""
import gzip, os, re, subprocess, sys
BASE = "http://deb.debian.org/debian"
OUT = "build/debs"
os.makedirs(OUT, exist_ok=True)
idx = subprocess.run(["curl", "-sL", f"{BASE}/dists/trixie/main/binary-arm64/Packages.gz"],
                     capture_output=True, check=True).stdout
pkgs = {}
cur = None
for line in gzip.decompress(idx).decode().splitlines():
    if not line:
        cur = None; continue
    if line.startswith("Package: "):
        cur = line[9:].strip(); pkgs[cur] = {}
    elif cur and ":" in line:
        k, v = line.split(":", 1); pkgs[cur][k.strip()] = v.strip()

need = ["kexec-tools"]
seen = set()
while need:
    name = need.pop()
    if name in seen or name not in pkgs:
        continue
    seen.add(name)
    p = pkgs[name]
    for dep in p.get("Depends", "").split(","):
        d = dep.split("|")[0].strip().split(" ")[0]
        if d and d not in seen and d in pkgs:
            need.append(d)
print("resolved:", len(seen), "packages")
for name in sorted(seen):
    p = pkgs[name]
    fn = p["Filename"]
    url = f"{BASE}/{fn}"
    dest = os.path.join(OUT, os.path.basename(fn))
    if not os.path.exists(dest):
        subprocess.run(["curl", "-sL", "--max-time", "120", "-o", dest, url], check=True)
    print(os.path.basename(fn))
