#!/usr/bin/env bash
# Guard dog test helper: sets off the three guard dogs on purpose, checks that each one
# barked exactly once, cleans up after itself, and writes evidence/guard-test.md.
#
#   ./start.sh                              (SysPet must be running, with the guard dog)
#   bash evidence/guard-test.sh
#
# What it does:
#   dog 1  opens a new listening port (a small web server on port 9999)
#   dog 2  adds a comment line to web/style.css (a watched file), and puts it back afterwards
#   dog 3  starts an unknown busy program: sha256sum /dev/zero
# Options (before the command):  WAIT=40 (seconds to wait)   TESTPORT=9999

WAIT=${WAIT:-40}
TESTPORT=${TESTPORT:-9999}

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ALERTS="$ROOT/data/alerts.log"
CSS="$ROOT/web/style.css"
BACKUP=/tmp/syspet-style.css.bak
MD="$ROOT/evidence/guard-test.md"

# ---------- checks ----------
PIDFILE="$ROOT/run/guard.pid"
if [ ! -f "$PIDFILE" ] || ! kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
  echo "The guard dog is not running. Start SysPet first:  ./start.sh"; exit 1
fi
[ -f "$CSS" ] || { echo "web/style.css was not found."; exit 1; }
if ss -tuln 2>/dev/null | grep -q ":$TESTPORT "; then
  echo "Port $TESTPORT is already in use. Try: TESTPORT=9998 bash evidence/guard-test.sh"; exit 1
fi

# the guard learns what is normal when it starts: give it time
GPID=$(cat "$PIDFILE")
age=$(ps -o etimes= -p "$GPID" | tr -d ' ')
if [ "${age:-0}" -lt 15 ]; then
  echo "Waiting for the guard dog to learn what is normal..."
  sleep $(( 15 - ${age:-0} ))
fi

# ---------- always clean up, even on Ctrl+C ----------
SRV=""; HOG=""
cleanup() {
  [ -n "$SRV" ] && kill "$SRV" 2>/dev/null
  [ -n "$HOG" ] && kill "$HOG" 2>/dev/null
  if [ -f "$BACKUP" ]; then cp "$BACKUP" "$CSS" && rm -f "$BACKUP"; fi
}
trap cleanup EXIT INT TERM

# ---------- set off the three dogs ----------
cp "$CSS" "$BACKUP"
t0=$(date +%s); clock0=$(date +%T)

python3 -m http.server "$TESTPORT" --bind 127.0.0.1 > /dev/null 2>&1 &     # dog 1
SRV=$!
echo "/* guard dog test */" >> "$CSS"                                       # dog 2
sha256sum /dev/zero > /dev/null &                                          # dog 3
HOG=$!

echo "All three triggers are running ($clock0)."
echo
echo "    >>> TAKE YOUR SCREENSHOT NOW <<<"
echo "    The pet should turn Scared. Show the SysPet page AND this terminal"
echo "    (so your username and hostname are visible)."
echo "    Save it as: evidence/guard-test.png"
echo
echo "Waiting $WAIT seconds for the guard dog to bark..."
sleep "$WAIT"
t1=$(date +%s); clock1=$(date +%T)

cleanup                      # stop the server and the busy program, put style.css back
trap - EXIT INT TERM
echo "Cleaned up: the test server and the busy program are stopped, web/style.css is restored."

# ---------- read the result ----------
alerts=$(awk -F'|' -v a="$t0" -v b="$t1" '$1 >= a && $1 <= b && $2 == "security" {print}' "$ALERTS" 2>/dev/null)
n1=$(grep -c "new listening port: tcp 127.0.0.1:$TESTPORT" <<< "$alerts")
n2=$(grep -c "watched files changed: .*web/style.css" <<< "$alerts")
n3=$(grep -c "unknown process 'sha256sum'" <<< "$alerts")

verdict() { case "$1" in 1) echo "PASS: barked once";; 0) echo "FAIL: did not bark";; *) echo "barked $1 times";; esac; }
v1=$(verdict "$n1"); v2=$(verdict "$n2"); v3=$(verdict "$n3")

# ---------- write the notes ----------
F='```'
{
  echo "# Guard dog test"
  echo
  echo "**Member:** $(git -C "$ROOT" config user.name 2>/dev/null)"
  echo "**Username / hostname:** $(whoami)@$(hostname)"
  echo "**Date:** $(date +%F) (times are from the VM clock)"
  echo "**Times:** triggers started $clock0, checked $clock1"
  echo
  echo "## What we did"
  echo
  echo "$F"bash
  echo "./start.sh                                          # SysPet running, the guard dog has learned what is normal"
  echo "bash evidence/guard-test.sh                         # this helper runs the three triggers below"
  echo "python3 -m http.server $TESTPORT --bind 127.0.0.1 & # dog 1: a new listening port"
  echo "echo \"/* guard dog test */\" >> web/style.css        # dog 2: a watched file changes (put back afterwards)"
  echo "sha256sum /dev/zero > /dev/null &                   # dog 3: an unknown busy program"
  echo "$F"
  echo
  echo "## Result"
  echo
  echo "| Dog | Trigger | Result |"
  echo "|---|---|---|"
  echo "| 1. Ports | new port $TESTPORT | $v1 |"
  echo "| 2. Files | web/style.css changed | $v2 |"
  echo "| 3. Processes | sha256sum using a lot of CPU | $v3 |"
  echo
  echo "Alerts written to data/alerts.log during the test:"
  echo "$F"
  if [ -n "$alerts" ]; then echo "$alerts"; else echo "(none)"; fi
  echo "$F"
  echo
  echo "Mood seen on the page: (write it here, for example Scared)"
  echo
  echo "## Screenshot"
  echo
  echo "![Guard dog test](guard-test.png)"
  echo
  echo "## Conclusion"
  echo
  if [ "$n1" = 1 ] && [ "$n2" = 1 ] && [ "$n3" = 1 ]; then
    echo "Each guard dog barked exactly once for its own trigger, with a clear reason, and the pet turned Scared. After the test we stopped the test programs and restored web/style.css."
  else
    echo "Not every dog barked exactly once (see the table). Possible reasons: the guard dog had not finished learning, the test waited too short a time, or a machine with few CPU cores shares the CPU so the busy program stays below 50 %. The logs are in logs/guard.log."
  fi
} > "$MD"

echo
echo "Result:"
echo "  dog 1 (ports):     $v1"
echo "  dog 2 (files):     $v2"
echo "  dog 3 (processes): $v3"
echo
echo "Notes written to evidence/guard-test.md"
echo "Now: save your screenshot as evidence/guard-test.png and write the mood you saw in the notes."
echo "The pet stays Scared for 5 minutes after the last bark, so wait before you do the CPU demo."
