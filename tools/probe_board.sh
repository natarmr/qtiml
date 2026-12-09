#!/usr/bin/env bash
# probe_board.sh - read-only discovery of the Arduino Uno Q over its USB serial
# console. Writes nothing to the board: it only reads /proc, /sys and device
# tree from the running Linux side. Output is appended to board_facts.md.
#
# Usage: tools/probe_board.sh [tty-device]   (default /dev/ttyACM0)
# Needs read/write access to the tty (uucp group or sudo).
set -u
TTY="${1:-/dev/ttyACM0}"
OUT="${OUT:-board_facts.md}"
BAUD="${BAUD:-115200}"
LOG="$(mktemp /tmp/opencode/probe.XXXXXX.log)"

if [ ! -r "$TTY" ]; then echo "error: $TTY not readable (uucp group / sudo?)" >&2; exit 1; fi

# Open the console, send a sentinel, then a batch of read-only commands.
# `stty` settings are host-side only and do not change the board.
stty -F "$TTY" "$BAUD" raw -echo -echoe -echok 2>/dev/null || true

cmds=(
  "echo PROBE_BEGIN"
  "uname -a"
  "cat /etc/os-release 2>/dev/null | head -4"
  "cat /proc/cpuinfo | grep -E 'processor|BogoMIPS|Features|CPU implementer|CPU architecture|CPU variant|CPU part|CPU revision|Hardware|Revision' | head -60"
  "free -b; cat /proc/meminfo | head -5"
  "cat /proc/cmdline"
  "cat /proc/iomem | head -40"
  "cat /proc/partitions; lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT 2>/dev/null"
  "cat /proc/devicetree/../device-tree/model 2>/dev/null; cat /proc/device-tree/model 2>/dev/null | tr -d '\\0'; echo"
  "for c in /sys/devices/system/cpu/cpu*/cpufreq; do echo \$c: \$(cat \$c/scaling_cur_freq 2>/dev/null)/\$(cat \$c/cpuinfo_max_freq 2>/dev/null) gov=\$(cat \$c/scaling_governor 2>/dev/null); done"
  "for t in /sys/class/thermal/thermal_zone*; do echo \$t type=\$(cat \$t/type 2>/dev/null) temp=\$(cat \$t/temp 2>/dev/null); done"
  "echo PROBE_END"
)

{
  echo
  echo "## probe run $(date -u +%FT%TZ) on $TTY @ $BAUD"
  echo '```'
  for c in "${cmds[@]}"; do printf '%s\r\n' "$c"; done
  # read for up to 25 s, stop at the sentinel
  timeout 25 tee "$LOG" < "$TTY" > /dev/null &
  reader=$!
  for c in "${cmds[@]}"; do printf '%s\r' "$c" > "$TTY"; sleep 0.35; done
  wait $reader 2>/dev/null
  sed -n '/PROBE_BEGIN/,/PROBE_END/p' "$LOG" | tr -d '\r'
  echo '```'
} >> "$OUT"

echo "wrote $OUT (raw log $LOG)"
