#!/usr/bin/env bash
# SysPet stop script: stops everything that ./start.sh started.

cd "$(dirname "$0")" || exit 1

stopped=0
for f in run/*.pid; do
  [ -f "$f" ] || continue
  pid=$(cat "$f")
  name=$(basename "$f" .pid)
  if kill -0 "$pid" 2>/dev/null; then
    # "-$pid" means: the whole process group (the service and its children)
    kill -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null
    echo "stopped $name"
    stopped=1
  fi
  rm -f "$f"
done

[ "$stopped" = 0 ] && echo "Nothing was running."
echo "SysPet stopped."
