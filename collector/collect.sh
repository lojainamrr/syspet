#!/usr/bin/env bash
# SysPet collector ("the senses")
# Writes one CSV line every N seconds to data/history.csv
# Usage: ./collect.sh [interval_seconds]     (default 5)
#
# CSV format: ts,cpu,mem,disk,load,temp,extra
#   ts    = unix time (seconds)
#   cpu   = CPU usage in percent
#   mem   = memory used in percent
#   disk  = root disk used in percent
#   load  = 1-minute load average
#   temp  = CPU temperature in C (0 if not available, e.g. in a VM)
#   extra = our extra metric: number of zombie processes

INTERVAL=${1:-5}
MAX_LINES=20000          # rotate when the file gets bigger than this

HERE="$(cd "$(dirname "$0")" && pwd)"
DATA_DIR="$HERE/../data"
LOG="$DATA_DIR/history.csv"
mkdir -p "$DATA_DIR"

# Create the file with a header if it does not exist yet
[ -f "$LOG" ] || echo "ts,cpu,mem,disk,load,temp,extra" > "$LOG"

# ---------- CPU usage (%) ----------
# /proc/stat first line: cpu user nice system idle iowait irq softirq steal ...
# We read it twice, 1 second apart, and compare the two readings.
cpu_usage() {
  local _ u1 n1 s1 i1 w1 q1 sq1 st1 u2 n2 s2 i2 w2 q2 sq2 st2
  read -r _ u1 n1 s1 i1 w1 q1 sq1 st1 _ < /proc/stat
  sleep 1
  read -r _ u2 n2 s2 i2 w2 q2 sq2 st2 _ < /proc/stat
  local total1=$((u1+n1+s1+i1+w1+q1+sq1+st1))
  local total2=$((u2+n2+s2+i2+w2+q2+sq2+st2))
  local idle1=$((i1+w1)) idle2=$((i2+w2))
  local dt=$((total2-total1))
  local di=$((idle2-idle1))
  if [ "$dt" -le 0 ]; then echo 0; return; fi
  echo $(( 100 * (dt - di) / dt ))
}

# ---------- Memory used (%) ----------
mem_usage() {
  awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2}
       END { if (t>0) printf "%d", (t-a)*100/t; else print 0 }' /proc/meminfo
}

# ---------- Disk used (%) of / ----------
disk_usage() {
  df -P / | awk 'NR==2 {gsub("%","",$5); print $5}'
}

# ---------- Load average (1 min) ----------
load_avg() {
  cut -d' ' -f1 /proc/loadavg
}

# ---------- Temperature (C), 0 if not available ----------
temperature() {
  local f=/sys/class/thermal/thermal_zone0/temp
  if [ -r "$f" ]; then
    echo $(( $(cat "$f") / 1000 ))
  elif command -v sensors >/dev/null 2>&1; then
    sensors 2>/dev/null | awk '/^(Package id 0|Tctl|CPU|temp1)/ {
      for (i=1;i<=NF;i++) if ($i ~ /^\+[0-9.]+/) { gsub(/[+°C]/,"",$i); printf "%d", $i; found=1; exit } }
      END { if (!found) print 0 }'
  else
    echo 0
  fi
}

# ---------- Extra metric: zombie processes ----------
zombies() {
  ps -eo stat= | grep -c '^Z'
}

# ---------- Keep the log file from growing forever ----------
rotate_log() {
  local n
  n=$(wc -l < "$LOG")
  if [ "$n" -gt "$MAX_LINES" ]; then
    { head -n 1 "$LOG"; tail -n $((MAX_LINES / 2)) "$LOG"; } > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
  fi
}

trap 'echo "collector stopped"; exit 0' INT TERM

echo "collector started: interval=${INTERVAL}s, log=$LOG"

while true; do
  ts=$(date +%s)
  cpu=$(cpu_usage)            # this call takes 1 second
  mem=$(mem_usage)
  disk=$(disk_usage)
  load=$(load_avg)
  temp=$(temperature)
  extra=$(zombies)

  echo "$ts,$cpu,$mem,$disk,$load,$temp,$extra" >> "$LOG"
  rotate_log

  # cpu_usage already used 1 second, so sleep the rest of the interval
  rest=$((INTERVAL - 1))
  [ "$rest" -gt 0 ] && sleep "$rest"
done

