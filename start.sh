#!/usr/bin/env bash
# SysPet start script: replaces "docker compose up".
# Starts every part as its own background process:
#   collector  -> data/history.csv
#   alerts     -> data/alerts.log
#   brain      -> data/prediction.txt     (only if brain/predict.sh exists)
#   guard      -> security alerts         (only if guard/guard.sh exists)
#   web        -> http://localhost:8080
# Stop everything with ./stop.sh

cd "$(dirname "$0")" || exit 1
ROOT="$(pwd)"

INTERVAL=5            # seconds between measurements (collector, alerts, brain use the same)
PORT=${PORT:-8080}    # web port: PORT=9000 ./start.sh to use another one
BRAIN_EVERY=30        # the brain makes a new prediction every 30 seconds
BRAIN_LIMIT=10        # brain warns if the predicted CPU % is above this (same as our Tired limit)

# ---------- checks ----------
command -v python3 >/dev/null 2>&1 || { echo "python3 is needed for the web server."; exit 1; }

mkdir -p data run logs
ln -sfn ../data web/data          # lets the web page read the data folder

# already running? (a PID file whose process is still alive)
for f in run/*.pid; do
  [ -f "$f" ] || continue
  if kill -0 "$(cat "$f")" 2>/dev/null; then
    echo "SysPet is already running. Run ./stop.sh first."
    exit 1
  fi
done
rm -f run/*.pid                   # remove old PID files of dead processes

if ss -ltn 2>/dev/null | grep -q ":$PORT "; then
  echo "Port $PORT is already in use. Try: PORT=9000 ./start.sh"
  exit 1
fi

# ---------- start one service ----------
# start_service NAME FOLDER COMMAND...
# - cd into the folder, run the command in the background
# - setsid gives it its own process group, so ./stop.sh can stop it with all its children
# - output goes to logs/NAME.log, and the PID is saved in run/NAME.pid
start_service() {
  local name=$1 dir=$2
  shift 2
  ( cd "$dir" && exec setsid "$@" >> "$ROOT/logs/$name.log" 2>&1 ) &
  echo $! > "run/$name.pid"
  echo "  started $name"
}

echo "Starting SysPet..."

start_service collector collector bash ./collect.sh "$INTERVAL"
start_service alerts    collector bash ./alert.sh "$INTERVAL"

if [ -f brain/predict.sh ]; then
  start_service brain brain bash -c "while true; do bash ./predict.sh $INTERVAL $BRAIN_LIMIT > ../data/prediction.tmp && mv ../data/prediction.tmp ../data/prediction.txt; sleep $BRAIN_EVERY; done"
else
  echo "  skipping brain (brain/predict.sh is not written yet)"
fi

if [ -f guard/guard.sh ]; then
  start_service guard guard bash ./guard.sh
else
  echo "  skipping guard dog (guard/guard.sh is not written yet)"
fi

start_service web web python3 -m http.server "$PORT" --bind 127.0.0.1

# ---------- did everything start? ----------
sleep 1
failed=0
for f in run/*.pid; do
  if ! kill -0 "$(cat "$f")" 2>/dev/null; then
    echo "  PROBLEM: $(basename "$f" .pid) stopped right away. See logs/$(basename "$f" .pid).log"
    failed=1
  fi
done

[ "$failed" = 0 ] && echo "SysPet is running at http://localhost:$PORT"
echo "Stop it with ./stop.sh   (logs are in the logs/ folder)"
