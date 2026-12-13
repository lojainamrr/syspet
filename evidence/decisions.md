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

- **Options / Choice / Why:** to be written when the guard dog is built.
