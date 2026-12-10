#!/usr/bin/env bash
# SysPet brain: predicts what is going to happen in the next 30 minutes.
#
# How it works (a "trend" prediction):
#   1. It learns from the last 30 minutes of data/history.csv.
#   2. For CPU, memory and disk it draws the straight line that best fits those
#      measurements (least squares: the trend).
#   3. It follows that line 30 minutes into the future.
#   4. If a predicted value crosses a limit, the first word of the answer is WORRIED
#      and the web page turns the pet into its Worried face.
#
# Output: ONE line, written to the screen. start.sh saves it in data/prediction.txt.
#   WORRIED: in 30 min: CPU predicted 21% (now 14%, +0.9%/min, Tired limit 10%)
#   OK: in 30 min expect CPU ~1%, memory ~9%, disk ~40% (below the limits; normal CPU here is 0.4%)
#   LEARNING: ...   (not enough data yet)
#   WAITING: ...    (the collector is not running)
#
# Usage: ./predict.sh [collector_interval_seconds] [cpu_limit_percent]
#   The interval is only used to decide how old "fresh" data may be: the maths uses the
#   real time stamps (the ts column), so it also works when the collector skipped a few seconds.

INTERVAL=${1:-5}
CPU_LIMIT=${2:-10}            # same as our Tired limit (alert.sh, web/app.js, DESIGN.md)
DISK_LIMIT=${DISK_LIMIT:-85}  # same as our Hungry limit (TODO: set after the disk test)
MEM_LIMIT=${MEM_LIMIT:-90}    # memory has no mood of its own, but running out of it is trouble

WINDOW=${WINDOW:-1800}        # learn from the last 30 minutes (seconds)
HORIZON=${HORIZON:-1800}      # look 30 minutes ahead (seconds)
MIN_SPAN=${MIN_SPAN:-300}     # need at least 5 minutes of data before predicting
LAST_ROWS=${LAST_ROWS:-2000}  # never read more than this many lines

HERE="$(cd "$(dirname "$0")" && pwd)"
HIST=${HIST_FILE:-$HERE/../data/history.csv}
NOW=${NOW:-$(date +%s)}
MAX_AGE=$(( INTERVAL * 6 > 30 ? INTERVAL * 6 : 30 ))   # newest line must be this fresh

if [ ! -f "$HIST" ]; then
  echo "WAITING: no history yet. Is the collector running?"
  exit 0
fi

# the header line + the newest rows (the header tells awk which column is which)
{ head -n 1 "$HIST"; tail -n "$LAST_ROWS" "$HIST"; } | awk -F, \
  -v now="$NOW" -v maxage="$MAX_AGE" -v window="$WINDOW" -v horizon="$HORIZON" \
  -v minspan="$MIN_SPAN" -v cpulimit="$CPU_LIMIT" -v disklimit="$DISK_LIMIT" -v memlimit="$MEM_LIMIT" '

# Least-squares line through the points (T[i], A[i]) for i = s..n.
# Sets: slope (per second), icpt (value at x = 0), mean.
function fit(A,   i, x, k, sx, sy, sxx, sxy, den) {
  k = 0; sx = 0; sy = 0; sxx = 0; sxy = 0
  for (i = s; i <= n; i++) {
    x = T[i] - T[s]                  # seconds since the start of the window
    k++; sx += x; sy += A[i]; sxx += x * x; sxy += x * A[i]
  }
  mean = sy / k
  den = k * sxx - sx * sx
  if (den == 0) slope = 0; else slope = (k * sxy - sx * sy) / den
  icpt = (sy - slope * sx) / k
}

function clamp(v) { return v < 0 ? 0 : (v > 100 ? 100 : v) }

NR == 1 { for (i = 1; i <= NF; i++) col[$i] = i; next }      # header: remember the column numbers
$1 ~ /^[0-9]+$/ {                                              # a data line (the second header copy is skipped)
  n++
  T[n] = $1; C[n] = $(col["cpu"]); M[n] = $(col["mem"]); D[n] = $(col["disk"])
}

END {
  if (!("cpu" in col) || !("mem" in col) || !("disk" in col)) { print "ERROR: history.csv needs the columns cpu, mem and disk"; exit }
  if (n < 2) { print "WAITING: no measurements yet. Is the collector running?"; exit }

  age = now - T[n]
  if (age > maxage) { printf "WAITING: no fresh measurements (the newest is %d s old). Is the collector running?\n", age; exit }

  s = n                                                        # first row of the last 30 minutes
  while (s > 1 && T[s - 1] >= T[n] - window) s--
  span = T[n] - T[s]; k = n - s + 1
  if (span < minspan || k < 20) {
    printf "LEARNING: still learning what is normal (%d of %d seconds of data so far)\n", span, minspan
    exit
  }

  future = span + horizon                                      # x of the moment "30 minutes from now"

  fit(C); pcpu = clamp(icpt + slope * future); normal = mean; scpu = slope * 60
  fit(M); pmem = clamp(icpt + slope * future); smem = slope * 60
  fit(D); pdisk = clamp(icpt + slope * future); sdisk = slope * 60

  msg = ""
  if (pcpu  >= cpulimit)  msg = msg sprintf("CPU predicted %.0f%% (now %d%%, %+.1f%%/min, Tired limit %d%%); ", pcpu, C[n], scpu, cpulimit)
  if (pdisk >= disklimit) msg = msg sprintf("disk predicted %.0f%% (now %d%%, %+.2f%%/min, Hungry limit %d%%); ", pdisk, D[n], sdisk, disklimit)
  if (pmem  >= memlimit)  msg = msg sprintf("memory predicted %.0f%% (now %d%%, %+.2f%%/min, limit %d%%); ", pmem, M[n], smem, memlimit)

  if (msg != "") {
    sub(/; $/, "", msg)
    printf "WORRIED: in %d min: %s\n", horizon / 60, msg
  } else {
    printf "OK: in %d min expect CPU ~%.0f%%, memory ~%.0f%%, disk ~%.0f%% (below the limits; normal CPU here is %.1f%%)\n", horizon / 60, pcpu, pmem, pdisk, normal
  }
}'
