#!/usr/bin/env bash
# Read-only backup of the Uno Q's key partitions over adb to ./backup/.
set -euo pipefail
cd "$(dirname "$0")/.."
ADB=tools/platform-tools/adb
PW=arduino
mkdir -p backup
PARTLABELS="boot_a boot_b uefi_a uefi_b uefi_dtb_a uefi_dtb_b rootfs userdata misc persist"

echo "Backup started $(date -u +%FT%TZ)" | tee backup/README.txt
$ADB shell "sudo -S -p '' bash -c 'for p in $PARTLABELS; do d=\$(readlink -f /dev/disk/by-partlabel/\$p 2>/dev/null); [ -n \"\$d\" ] && echo \"\$p \$(blockdev --getsize64 \$d 2>/dev/null) \$(basename \$d)\"; done'" 2>/dev/null | tr -d '\r' | tee backup/partitions.txt

while read -r part size dev; do
  [ -z "$part" ] && continue
  if [ "$size" -gt 1500000000 ] 2>/dev/null; then
    echo "SKIP $part (large, $size bytes) — back up files instead"
    continue
  fi
  echo "backing up $part ($dev, $size bytes)..."
  printf '%s\n' "$PW" | $ADB shell "sudo -S -p '' dd if=$dev bs=1M status=none" > "backup/$part.img"
  ls -l "backup/$part.img"
done < backup/partitions.txt

echo "Backup finished $(date -u +%FT%TZ)" >> backup/README.txt
echo "Backup directory: $(pwd)/backup"
