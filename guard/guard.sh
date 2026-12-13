#!/usr/bin/env bash
# SysPet guard dog: three watchers that protect our own machine.
#
#   dog 1  PORTS      a NEW listening network port appears          (ss -tuln)
#   dog 2  FILES      one of our scripts / web files, /etc/passwd or /etc/hosts changes   (sha256sum)
#   dog 3  PROCESSES  an UNKNOWN program keeps using a lot of CPU   (ps)
#
# When a dog barks it appends one line to data/alerts.log:
#       ts|security|reason
# and the web page turns the pet into its Scared face for a few minutes.
#
# The guard learns what is "normal" when it starts, so it only reports what changes AFTER that.
# It needs no root rights: run SysPet as a normal user, never with sudo.
# Usage: ./guard.sh [interval_seconds]        (default 10)

INTERVAL=${1:-10}
STARTUP_WAIT=${STARTUP_WAIT:-6}      # let the other services start first, so their ports count as normal
PROC_CPU=${PROC_CPU:-50}             # a process above this CPU % ...
# ... that is not in this list of known programs ...
# ("yes" is in the list because it is our own stress-test tool. To test dog 3 use: sha256sum /dev/zero &)
ALLOWED_RE='^(bash|sh|zsh|python3?|yes|Xorg|Xwayland|xfwm4|xfce4-.*|xfdesktop|firefox.*|Isolated Web.*|Web Content|WebExtensions|Privileged.*|RDD.*|Socket.*|Utility.*|GPU.*|gnome-.*|kwin.*|plasma.*|code|chrom.*|VBox.*|systemd.*)$'
# ... for two checks in a row, makes the dog bark.

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
DATA_DIR="$ROOT/data"
ALERTS="$DATA_DIR/alerts.log"
mkdir -p "$DATA_DIR"

# ---------- helpers ----------

# bark REASON: write the alert and print it
bark() {
  echo "$(date +%s)|security|$1" >> "$ALERTS"
  echo "BARK: $1"
}

# make a safe array key out of any text (IPv6 ports contain brackets)
key() { printf '%s' "${1//[^[:alnum:].:]/_}"; }

# ---------- dog 1: ports ----------
current_ports() {
  ss -tuln 2>/dev/null | awk 'NR>1 {print $1, $5}' | sort -u      # e.g.  tcp 127.0.0.1:8080
}

declare -A seen_port
guard_ports() {
  local line k newports
  local -A now=()
  # lines that are in the current list but were not in the baseline
  newports=$(comm -13 <(printf '%s\n' "$ports_base") <(current_ports))
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    k=$(key "$line")
    now[$k]=1
    if [ -z "${seen_port[$k]}" ]; then            # bark once per new port
      seen_port[$k]=1
      bark "new listening port: $line"
    fi
  done <<< "$newports"
  for k in "${!seen_port[@]}"; do                 # forget ports that closed again
    [ -z "${now[$k]}" ] && unset "seen_port[$k]"
  done
}

# ---------- dog 2: files ----------
watch_files() {
  ls /etc/passwd /etc/hosts \
     "$ROOT"/start.sh "$ROOT"/stop.sh \
     "$ROOT"/collector/*.sh "$ROOT"/brain/*.sh "$ROOT"/guard/*.sh \
     "$ROOT"/web/*.html "$ROOT"/web/*.js "$ROOT"/web/*.css 2>/dev/null
}

current_hashes() {
  watch_files | xargs -d '\n' -r sha256sum 2>/dev/null | sort -k2
}

last_files_sig=""
guard_files() {
  local sig
  # paths that were added, removed or changed compared with the baseline
  sig=$(diff <(printf '%s\n' "$files_base") <(current_hashes) | awk '/^[<>]/ {print $3}' | sort -u | tr '\n' ' ')
  if [ -n "$sig" ] && [ "$sig" != "$last_files_sig" ]; then   # bark again only if the list changes
    bark "watched files changed: ${sig//$ROOT\//}"      # show short paths, e.g. start.sh
  fi
  last_files_sig=$sig
}

# ---------- dog 3: processes ----------
declare -A prev_hot alerted_pid
guard_processes() {
  local pid cpu comm cpu_int p
  local -A now_hot=()
  while read -r pid cpu comm; do
    [ -z "$pid" ] && continue
    cpu_int=${cpu%%.*}
    [ "${cpu_int:-0}" -ge "$PROC_CPU" ] || continue          # not busy enough
    [[ $comm =~ $ALLOWED_RE ]] && continue                    # a program we know
    now_hot[$pid]=$comm
    # busy now AND at the last check, and not reported yet: bark
    if [ -n "${prev_hot[$pid]}" ] && [ -z "${alerted_pid[$pid]}" ]; then
      alerted_pid[$pid]=1
      bark "unknown process '$comm' (pid $pid) is using ${cpu}% CPU"
    fi
  done < <(ps -eo pid=,pcpu=,comm= --sort=-pcpu | head -n 8)

  prev_hot=()
  for p in "${!now_hot[@]}"; do prev_hot[$p]=${now_hot[$p]}; done
  for p in "${!alerted_pid[@]}"; do                           # forget processes that ended
    [ -z "${now_hot[$p]}" ] && unset "alerted_pid[$p]"
  done
}

# ---------- start ----------
trap 'echo "guard dog stopped"; exit 0' INT TERM

if [ "$(id -u)" = 0 ]; then
  echo "WARNING: the guard dog is running as root. SysPet should run as a normal user."
fi

echo "guard dog started: interval=${INTERVAL}s, alerts=$ALERTS"
sleep "$STARTUP_WAIT"

ports_base=$(current_ports)          # what is normal right now
files_base=$(current_hashes)
echo "learned what is normal: $(printf '%s\n' "$ports_base" | grep -c .) listening ports, $(printf '%s\n' "$files_base" | grep -c .) watched files"

while true; do
  guard_ports
  guard_files
  guard_processes
  sleep "$INTERVAL"
done
