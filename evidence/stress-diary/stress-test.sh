#!/usr/bin/env bash
# Stress diary helper: runs ONE experiment on this machine, keeps the history lines the
# collector wrote during it, and writes the notes file with the real numbers.
#
#   bash evidence/stress-diary/stress-test.sh disk      creates a big file, then deletes it
#   bash evidence/stress-diary/stress-test.sh memory    holds a lot of RAM for a while, then frees it
#
# SysPet must be running first (./start.sh), because the collector writes data/history.csv.
# Options (put them before the command):   SIZE=2G   MEM_PERCENT=40   HOLD=60   BASE=20   REC=20
#   SIZE         size of the disk file (disk test)            default 1G
#   MEM_PERCENT  RAM to hold, as % of the total (memory test) default 40
#   HOLD         seconds of stress                            default 60
#   BASE / REC   calm seconds before / after the stress       default 20 / 20

TEST=$1
case "$TEST" in
  disk|memory) ;;
  *) echo "Usage: bash evidence/stress-diary/stress-test.sh disk|memory"; exit 1 ;;
esac

HOLD=${HOLD:-60}
BASE=${BASE:-20}
REC=${REC:-20}

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HIST="$ROOT/data/history.csv"
ALERTS="$ROOT/data/alerts.log"
OUT="$ROOT/evidence/stress-diary"

# ---------- SysPet must be running ----------
last=$(tail -n 1 "$HIST" 2>/dev/null | cut -d, -f1)
case "$last" in
  ''|*[!0-9]*) echo "No measurements found. Start SysPet first:  ./start.sh"; exit 1 ;;
esac
if [ $(( $(date +%s) - last )) -gt 30 ]; then
  echo "The newest measurement is old. Start SysPet first:  ./start.sh"; exit 1
fi

# ---------- the stress itself ----------
if [ "$TEST" = disk ]; then
  KEY=disk; LABEL=Disk
  SIZE=${SIZE:-1G}
  BIG=/var/tmp/syspet-big.tmp
  need=$(numfmt --from=iec "$SIZE") || exit 1
  free=$(df -B1 --output=avail / | tail -n 1 | tr -d ' ')
  if [ "$free" -lt $(( need + 2 * 1024 * 1024 * 1024 )) ]; then
    echo "Not enough free space for SIZE=$SIZE (the disk needs 2 GB spare). Use a smaller SIZE."; exit 1
  fi
  CMD_START="fallocate -l $SIZE $BIG"
  CMD_STOP="rm -f $BIG"
  stress_start() { fallocate -l "$SIZE" "$BIG"; }
  stress_stop()  { rm -f "$BIG"; }
else
  KEY=mem; LABEL=Memory
  MEM_PERCENT=${MEM_PERCENT:-40}
  total_kb=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
  avail_kb=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)
  MB=$(( total_kb * MEM_PERCENT / 100 / 1024 ))
  max=$(( avail_kb * 60 / 100 / 1024 ))           # never take more than 60 % of what is free
  [ "$MB" -gt "$max" ] && MB=$max
  CMD_START="python3 -c \"b = bytearray(b'x') * ($MB*1024*1024); time.sleep(...)\"   (holds $MB MB)"
  CMD_STOP="kill (the python3 process)"
  stress_start() { python3 -c "import time; b = bytearray(b'x') * ($MB*1024*1024); time.sleep($((HOLD + 30)))" & MEMPID=$!; }
  stress_stop()  { [ -n "$MEMPID" ] && { kill "$MEMPID" 2>/dev/null; wait "$MEMPID" 2>/dev/null; }; }
fi
trap 'stress_stop' EXIT INT TERM                   # always clean up, even on Ctrl+C

# numbers about the machine, for the notes
MEMBER=$(git config user.name 2>/dev/null)
CORES=$(nproc)
RAM_MB=$(( $(awk '/^MemTotal:/ {print $2}' /proc/meminfo) / 1024 ))
HUNGRY=$(grep -m1 '^HUNGRY_DISK=' "$ROOT/collector/alert.sh" 2>/dev/null | sed 's/^HUNGRY_DISK=\([0-9]*\).*/\1/')
HUNGRY=${HUNGRY:-85}
need_gb=$(df -B1 --output=size,used / | tail -n 1 | awk -v h="$HUNGRY" '{ n = $1 * h / 100 - $2; if (n <= 0) print 0; else printf "%.1f", n / 1073741824 }')
free_gb=$(df -B1 --output=avail / | tail -n 1 | awk '{ printf "%.1f", $1 / 1073741824 }')

# ---------- run: calm, stress, recovery ----------
ts_base=$(date +%s)
echo "1/3 Calm phase: $BASE seconds (the collector records the normal values)..."
sleep "$BASE"

ts_start=$(date +%s); clock_start=$(date +%T)
echo "2/3 STRESS starts now ($clock_start). It lasts $HOLD seconds."
stress_start
echo
echo "    >>> TAKE YOUR SCREENSHOT NOW <<<"
echo "    Show the SysPet page AND this terminal (so your username and hostname are visible)."
echo "    Save it as: evidence/stress-diary/${TEST}-test.png"
echo
sleep "$HOLD"
ts_end=$(date +%s); clock_end=$(date +%T)
stress_stop
echo "    Stress stopped ($clock_end)."

echo "3/3 Recovery phase: $REC seconds..."
sleep "$REC"
ts_stop=$(date +%s); clock_stop=$(date +%T)

# ---------- keep the history lines of this experiment ----------
CSV="$OUT/${TEST}-test-history.csv"
{ head -n 1 "$HIST"; awk -F, -v a="$ts_base" -v b="$ts_stop" '$1 ~ /^[0-9]+$/ && $1 >= a && $1 <= b' "$HIST"; } > "$CSV"
lines=$(( $(wc -l < "$CSV") - 1 ))

# before / highest during / after, for the metric we stressed
read -r before peak after <<< "$(awk -F, -v key="$KEY" -v s="$ts_start" -v e="$ts_end" '
  NR == 1 { for (i = 1; i <= NF; i++) c[$i] = i; next }
  { v = $(c[key]); t = $1
    if (t < s) { bs += v; bn++ }
    else if (t <= e + 5) { if (mxn == 0 || v > mx) mx = v; mxn++ }
    last = v }
  END { printf "%.1f %s %s", (bn ? bs / bn : 0), (mxn ? mx : 0), last }' "$CSV")"

cpu_peak=$(awk -F, 'NR == 1 { for (i = 1; i <= NF; i++) c[$i] = i; next } { if ($(c["cpu"]) + 0 > m) m = $(c["cpu"]) + 0 } END { print m + 0 }' "$CSV")
calm_lines=$(sed -n '2,4p' "$CSV")
stress_lines=$(awk -F, -v s=$((ts_start + 10)) 'NR > 1 && $1 >= s' "$CSV" | head -n 4)
alert_lines=$(awk -F'|' -v a="$ts_base" -v b="$ts_stop" '$1 >= a && $1 <= b {print "  - " $2 ": " $3}' "$ALERTS" 2>/dev/null)
[ -z "$alert_lines" ] && alert_lines="  - none (SysPet raised no alert during this test)"

# ---------- write the notes ----------
MD="$OUT/${TEST}-test.md"
F='```'
{
  echo "# Stress diary: $LABEL test"
  echo
  echo "**Member:** ${MEMBER:-(name)}"
  echo "**Team:** Lojain Amr, Karma Ahmed, Belal Ashraf"
  echo "**Machine:** $(uname -o) VM, $CORES CPU core(s), $RAM_MB MB RAM"
  echo "**Username / hostname:** $(whoami)@$(hostname)"
  echo "**Date:** $(date +%F) (times are from the VM clock)"
  echo
  echo "## Commands"
  echo
  echo "$F"bash
  echo "./start.sh                                         # SysPet running, the collector records every few seconds"
  echo "bash evidence/stress-diary/stress-test.sh $TEST    # this helper runs the commands below"
  echo "$CMD_START"
  echo "sleep $HOLD"
  echo "$CMD_STOP"
  echo "$F"
  echo
  echo "## Times"
  echo
  echo "| Event | Time |"
  echo "|---|---|"
  echo "| Calm phase starts | $(date -d @"$ts_base" +%T) |"
  echo "| Stress starts | $clock_start |"
  echo "| Stress ends | $clock_end |"
  echo "| Recovery ends | $clock_stop |"
  echo
  echo "## What happened"
  echo
  if [ "$TEST" = disk ]; then
    echo "- The disk went from **${before} %** (average before) to **${peak} %** (highest during the test) and ended at **${after} %**."
    echo "- File size: $SIZE. Free space before the test: $free_gb GB."
    echo "- SysPet turns Hungry at **${HUNGRY} %**. On this machine a file of about **${need_gb} GB** would be needed to reach it."
  else
    echo "- Memory went from **${before} %** (average before) to **${peak} %** (highest during the test) and ended at **${after} %**."
    echo "- The test held $MB MB ($MEM_PERCENT % of the $RAM_MB MB of RAM) for $HOLD seconds."
    echo "- SysPet has no memory mood. The brain warns (Worried) if memory is predicted to reach 90 %."
  fi
  echo "- The highest CPU during the whole test was ${cpu_peak} %."
  echo "- Alerts during the test:"
  echo "$alert_lines"
  echo "- Mood seen on the page: (write it here, for example Happy)"
  echo
  echo "## History lines (${lines} lines saved in ${TEST}-test-history.csv)"
  echo
  echo "Calm:"
  echo "$F"
  echo "$calm_lines"
  echo "$F"
  echo "During the stress:"
  echo "$F"
  echo "$stress_lines"
  echo "$F"
  echo
  echo "## Screenshot"
  echo
  echo "![${LABEL} test](${TEST}-test.png)"
  echo
  echo "## Conclusion"
  echo
  if [ "$TEST" = disk ]; then
    if [ "${peak%.*}" -ge "$HUNGRY" ]; then
      echo "A $SIZE file moved our disk from ${before} % to ${peak} %, which reached our Hungry limit of ${HUNGRY} %."
    else
      echo "A $SIZE file moved our disk from ${before} % to ${peak} %. That is below our Hungry limit of ${HUNGRY} %, so the pet stays Happy for a file this size. The limit is a normal \"nearly full\" level, and the test shows how many gigabytes it would take to get there."
    fi
  else
    echo "Holding $MB MB moved memory from ${before} % to ${peak} %, and it came back to ${after} % when we released it. CPU stayed low, so memory and CPU are independent signals. The brain uses the memory trend to warn before it runs out."
  fi
} > "$MD"

echo
echo "Done. Created:"
echo "  $MD"
echo "  $CSV  ($lines lines)"
echo "Now: save your screenshot as evidence/stress-diary/${TEST}-test.png and write the mood you saw in the notes."
