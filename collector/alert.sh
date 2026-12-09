#!/usr/bin/env bash
# SysPet alerts (part of the senses)
# Every few seconds it reads the newest line of data/history.csv.
# When a value CROSSES a threshold it appends ONE line to data/alerts.log:
#       ts|mood|reason
# The web page shows the last 5 lines of that file.
# Usage: ./alert.sh [interval_seconds]      (default 5)

INTERVAL=${1:-5}

# ---- thresholds: keep them the same as CONFIG in web/app.js and in DESIGN.md ----
TIRED_CPU=10        # CPU %   (our VM idles at 0-1 %, one busy core is about 14 %)
TIRED_LOAD=0.8      # load average
HUNGRY_DISK=85      # disk %  (TODO: set after the disk test)
FEVER_TEMP=80       # temperature in C
FEVER_EXTRA=3       # zombie processes (our extra metric; a VM has no temperature sensor)
STALE=30            # ignore measurements older than this many seconds
MAX_ALERTS=500      # keep alerts.log from growing forever

HERE="$(cd "$(dirname "$0")" && pwd)"
DATA_DIR="$HERE/../data"
HIST="$DATA_DIR/history.csv"
ALERTS="$DATA_DIR/alerts.log"
mkdir -p "$DATA_DIR"

# a >= b, also for decimal numbers (bash itself can only compare integers)
ge() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a >= b) }'; }

# remembers which alerts are already "on", so we alert once per event, not every 5 seconds
declare -A active

# check MOOD ON(0/1) REASON
check() {
  local mood=$1 on=$2 reason=$3
  if [ "$on" = 1 ]; then
    if [ "${active[$mood]}" != 1 ]; then          # it just switched on
      active[$mood]=1
      echo "$(date +%s)|$mood|$reason" >> "$ALERTS"
      echo "ALERT $mood: $reason"
    fi
  else
    active[$mood]=0                                # it is OK again
  fi
}

rotate_alerts() {
  [ -f "$ALERTS" ] || return
  if [ "$(wc -l < "$ALERTS")" -gt "$MAX_ALERTS" ]; then
    tail -n $((MAX_ALERTS / 2)) "$ALERTS" > "$ALERTS.tmp" && mv "$ALERTS.tmp" "$ALERTS"
  fi
}

trap 'echo "alert script stopped"; exit 0' INT TERM
echo "alert script started: interval=${INTERVAL}s, alerts=$ALERTS"

while true; do
  if [ -f "$HIST" ]; then
    IFS=, read -r ts cpu mem disk load temp extra < <(tail -n 1 "$HIST")
    case "$ts" in
      ''|*[!0-9]*) ;;                              # empty line or the header: skip
      *)
        age=$(( $(date +%s) - ts ))
        if [ "$age" -le "$STALE" ]; then           # only look at fresh data
          # Tired: CPU or load high
          on=0; { ge "$cpu" "$TIRED_CPU" || ge "$load" "$TIRED_LOAD"; } && on=1
          check tired "$on" "CPU ${cpu}% / load ${load} (limits ${TIRED_CPU}% / ${TIRED_LOAD})"

          # Hungry: disk almost full
          on=0; ge "$disk" "$HUNGRY_DISK" && on=1
          check hungry "$on" "disk ${disk}% full (limit ${HUNGRY_DISK}%)"

          # Feverish: temperature high, or the extra metric high (VM)
          on=0; { ge "$temp" "$FEVER_TEMP" || ge "$extra" "$FEVER_EXTRA"; } && on=1
          check feverish "$on" "temperature ${temp} C / zombies ${extra}"
        fi
        ;;
    esac
  fi
  rotate_alerts
  sleep "$INTERVAL"
done
