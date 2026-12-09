#!/usr/bin/env bash
# bench_membw.sh - run the membw probe on the Uno Q for 1..4 processes and
# summarize aggregate streaming-read bandwidth. Total footprint per run is
# 512 MiB, split evenly across the processes.
set -u
ADB="${ADB:-tools/platform-tools/adb}"
TOTAL_MIB=512
REPS="${REPS:-3}"

$ADB push build/membw.elf /tmp/membw >/dev/null 2>&1
$ADB shell 'chmod +x /tmp/membw' >/dev/null 2>&1

echo "procs rep  per-proc ns        aggregate GB/s"
for n in 1 2 3 4; do
  for r in $(seq 1 "$REPS"); do
    out=$($ADB shell "
      for i in \$(seq 0 $((n-1))); do
        if command -v taskset >/dev/null; then
          taskset -c \$i /tmp/membw $TOTAL_MIB \$i $n &
        else
          /tmp/membw $TOTAL_MIB \$i $n &
        fi
      done
      wait" 2>/dev/null | tr -d '\r')
    # each line: "<checksum> <ns> <idx>"
    ns=$(echo "$out" | awk '{print $2}')
    max=$(echo "$ns" | sort -n | tail -1)
    bw=$(python3 -c "print(f'{$TOTAL_MIB*1048576/($max*1e-9)/1e9:.2f}')")
    echo "$n    $r   $(echo $ns | tr '\n' ' ')  $bw"
    sleep 1
  done
done
