# Decision log

Team: Lojain Amr, Karma Ahmed, Belal Ashraf

## Not using Docker

- **Options:** Docker Compose, or a start script that launches each part as its own process.
- **Choice:** `./start.sh` launches the collector, the brain, the guard dog and the web server, and `./stop.sh` stops them.
- **Why:** our TA, Eng. Mostafa Elshenawy, told us not to use Docker. Each part is still a separate process, so it could be put in containers later.
- **Confirmation:** told by TA Mostafa Elshenawy (screenshot: `ta-no-docker.png`).

## Collector (senses)

- **Options:** run `top -bn1` and cut the numbers out of it; use `vmstat`; read the files in `/proc` directly.
- **Choice:** read `/proc/stat`, `/proc/meminfo` and `/proc/loadavg` directly, plus `df` for the disk.
- **Why:** the numbers are already there as plain text, so we do not depend on how `top` formats its output. For CPU we read `/proc/stat` twice, one second apart, because it only holds totals since boot and the difference gives the real usage.

## Log format

- **Options:** CSV with a header, JSON Lines, pipe-separated text.
- **Choice:** CSV with a header: `ts,cpu,mem,disk,load,temp,extra`
- **Why:** awk can split it with `-F,` and JavaScript can split it with `.split(',')`, and the header makes the file easy to read.

## Extra metric

- **Options:** zombie processes, open files, logged-in users, USB devices.
- **Choice:** number of zombie processes.
- **Why:** we chose zombie processes because our VM has no temperature sensor, and zombies are normally 0, so any rise is a clear sign that a program is not cleaning up after itself.

## Thresholds

- **Evidence:** in the stress diary our VM idles at 0 to 1 % CPU, and one busy core (of 7) gives about 14 %.
- **Choice (CPU):** Tired when CPU is 10 % or higher.
- **Why:** it is above the idle noise, and we can reach it in the demo with one `yes` process without freezing the VM. The other thresholds will be added after the disk and memory tests.

## Web page (face)

- **Options / Choice / Why:** to be written when the page is built.

## Brain (prediction)

- **Options / Choice / Why:** to be written when the brain is built.

## Guard dog

- **Options:** (1) failed logins from `/var/log/auth.log`, (2) new listening ports with `ss`, (3) changed files with `sha256sum`, (4) unknown high-CPU processes with `ps`.
- **Choice:** three watchers in one script, `guard/guard.sh`: new listening ports, changed files, and unknown busy processes.
- **Why:** all three work for a normal user without root, and each one is easy to trigger live in the demo (open a new port, edit a file, start a busy program). We left out failed logins because Kali often has no `auth.log`, and a normal user usually cannot read it.
- **How it learns what is normal:** when it starts, it waits 6 seconds so SysPet's own web port counts as normal. Then it records the listening ports and the `sha256sum` of the files it watches (our scripts, our web files, `/etc/passwd`, `/etc/hosts`). After that it only reports differences.
- **Process rule:** a process barks when it uses 50 % CPU or more at two checks in a row and its name is not in the allowed list. Two checks in a row ignore short commands like `ps` or `awk`. `yes` is on the allowed list because it is our own stress tool, so the CPU demo makes the pet Tired and not Scared. To test this dog we use `sha256sum /dev/zero &`.
- **What it does when it finds something:** one line `ts|security|reason` goes to `data/alerts.log`, once per event, and the pet turns Scared for 5 minutes.
- **Limits:** `ps` shows the average CPU since a process started, so an old process that suddenly starts working hard is noticed slowly. Anything that was already running when the guard started counts as normal. It only watches the files in its list.
- **Why no containers:** our TA told us not to use Docker, so instead everything runs as a normal user and the web server only listens on `127.0.0.1`.
- **How we tested it:** (write the date here, and save a screenshot as `evidence/guard-test.png`)
  1. `python3 -m http.server 9999 --bind 127.0.0.1 &` gave the alert `new listening port: tcp 127.0.0.1:9999`.
  2. Adding a comment line to `collector/alert.sh` gave `watched files changed: collector/alert.sh`.
  3. `sha256sum /dev/zero > /dev/null &` gave `unknown process 'sha256sum' ... is using ...% CPU`.
  Each event gave exactly one alert, and the pet turned Scared.
