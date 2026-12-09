#!/usr/bin/env bash
# probe_board.sh - READ-ONLY discovery of the Arduino Uno Q (QRB2210 Debian side).
# Collects /proc, /sys, device-tree and dmesg facts over adb and appends them to
# board_facts.md. It writes nothing to the board.
#
# Usage: tools/probe_board.sh [adb-path]
set -u
ADB="${1:-tools/platform-tools/adb}"
OUT="${OUT:-board_facts.md}"

run() {  # run a shell snippet on the board, strip \r
  "$ADB" shell "$1" 2>&1 | tr -d '\r'
}

{
echo
echo "## Probe run: $(date -u +%FT%TZ)"
echo

echo '### Connection & identity'
run 'id; echo; hostname; echo; uname -a; echo; cat /etc/os-release | head -4'

echo
echo '### CPU (/proc/cpuinfo)'
run 'grep -E "^(processor|BogoMIPS|Features|CPU implementer|CPU architecture|CPU variant|CPU part|CPU revision)" /proc/cpuinfo'

echo
echo '### Memory'
run 'head -3 /proc/meminfo; echo; cat /proc/cmdline'

echo
echo '### DRAM layout (device tree memory nodes)'
run 'for m in /proc/device-tree/memory@*; do echo "$m:"; od -An -tx8 $m/reg; done'

echo
echo '### /proc/iomem (System RAM lines)'
run 'grep -E "System RAM|reserved" /proc/iomem | head -20'

echo
echo '### Device tree: board, PSCI, CPUs, console'
run 'echo -n "model: "; cat /proc/device-tree/model; echo
echo -n "compatible: "; cat /proc/device-tree/compatible | tr "\0" " "; echo
echo -n "psci compatible: "; cat /proc/device-tree/psci/compatible | tr -d "\0"; echo
echo -n "psci method: "; cat /proc/device-tree/psci/method | tr -d "\0"; echo
echo -n "stdout-path: "; cat /proc/device-tree/chosen/stdout-path | tr -d "\0"; echo
echo -n "u-boot version: "; cat /proc/device-tree/chosen/u-boot,version | tr -d "\0"; echo
for c in /proc/device-tree/cpus/cpu@*; do echo -n "$c: "; cat $c/compatible | tr "\0" " ";echo; done'

echo
echo '### UART / serial nodes in the device tree'
run 'find /proc/device-tree -name "*serial*" -o -name "*uart*" -o -name "*geniqup*" | head -20'

echo
echo '### CPU frequency'
run 'for c in /sys/devices/system/cpu/cpu*/cpufreq; do echo "$c cur=$(cat $c/scaling_cur_freq 2>/dev/null) min=$(cat $c/scaling_min_freq 2>/dev/null) max=$(cat $c/cpuinfo_max_freq 2>/dev/null) gov=$(cat $c/scaling_governor 2>/dev/null)"; done'

echo
echo '### Thermal zones (current / trips)'
run 'for t in /sys/class/thermal/thermal_zone*; do echo "$t $(cat $t/type 2>/dev/null) temp=$(cat $t/temp 2>/dev/null)"; for p in $t/trip_point_*_temp; do echo "    $(basename $p)=$(cat $p)"; done; done'

echo
echo '### Storage / partitions'
run 'lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS 2>/dev/null'
run 'echo; ls /dev/disk/by-partlabel/ | tr "\n" " "; echo'

echo
echo '### Boot'
run 'ls -la /boot 2>/dev/null | head -15; echo; cat /proc/consoles; echo; ps aux | grep -E "getty" | grep -v grep'
run 'dmesg | grep -iE "bootloader|u-boot|efi|fastboot|psci|serial|geni|uart|Memory:|memmap|reserved" | head -45'

echo
echo '### USB gadget / UDC'
run 'ls /sys/class/udc 2>/dev/null; cat /sys/class/udc/*/state 2>/dev/null; ls /sys/kernel/config/usb_gadget/ 2>/dev/null'

} >> "$OUT"
echo "appended to $OUT"
