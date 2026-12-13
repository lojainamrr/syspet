# DESIGN.md: Besela (SysPet)

Team: Lojain Amr, Karma Ahmed, Belal Ashraf.
Our creature is **Besela**, a dog. These are our five design choices. Git shows how they changed.

## A. Log format

The collector writes one line every 5 seconds (`INTERVAL` in `start.sh`) to `data/history.csv`. It is CSV with a header line.

| Column | Meaning | Example |
|---|---|---|
| `ts` | time, as unix seconds | `1796729043` |
| `cpu` | CPU used, % | `14` |
| `mem` | memory used, % | `9` |
| `disk` | root disk used, % | `40` |
| `load` | load average of the last minute | `0.40` |
| `temp` | CPU temperature in C, or `0` if there is no sensor | `0` |
| `extra` | our extra metric: zombie processes | `0` |

```
ts,cpu,mem,disk,load,temp,extra
1796729043,14,9,40,0.40,0,0
```

Other files in `data/`: `alerts.log` has one line per alert, `ts|type|reason`. `prediction.txt` has one line from the brain that starts with `OK`, `WORRIED`, `LEARNING` or `WAITING`.

**Why CSV:** `awk -F,` and JavaScript's `split(',')` both read it with one line of code, and the header makes the file easy to read. The web page, the brain and the report read the columns by their header names. `alert.sh` reads them by position, so a new column must be added at the end. When the file has more than 20000 lines, the collector keeps the header and the newest 10000.

## B. Thresholds

We chose them from our own measurements (`evidence/stress-diary/`, VM with 7 cores):

| What we measured | Value |
|---|---|
| CPU when idle | 0 to 1 % |
| CPU with one busy core (`yes`) | about 14 % (100 % / 7 cores) |
| Load average, idle / under stress | 0.07 to 0.3 / up to 1.07 |
| Memory, disk, zombies | 9 %, 40 %, 0 |
| Temperature | no sensor in the VM (`0`) |

| Mood | Rule | Why this value |
|---|---|---|
| Tired | CPU 10 % or more, or load 0.8 or more | above the idle noise (1 %), and below what one busy core gives (14 %), so one `yes` is enough for the demo. A 70 % limit would need all 7 cores, and that froze our VM |
| Hungry | disk 85 % or more | a normal "nearly full" level. Our disk idles at 40 %. `disk-test.md` shows how many GB it would take to get there |
| Feverish | temperature 80 C or more, or 3 or more zombies | a VM has no temperature, so the extra metric replaces it (see D) |
| Sleeping | CPU average under 3 % over the last 60 measurements (5 minutes) | idle is 0 to 1 %, with an occasional 3 to 5 % blip |
| Scared | a `security` alert from the guard dog in the last 5 minutes | long enough to notice it on the page |
| Worried | the brain predicts CPU 10 %, disk 85 % or memory 90 % in 30 minutes | the same limits as above, so a warning means "this mood is coming" |
| Happy | nothing above | default |

Priority when several apply: Scared, Feverish, Hungry, Tired, Worried, Sleeping, Happy.

**The values live in four places that must stay equal:** `collector/alert.sh`, the `CONFIG` block in `web/app.js`, `start.sh` (`BRAIN_LIMIT`) and `brain/predict.sh` (`DISK_LIMIT`, `MEM_LIMIT`).

## C. Personality

- **Name:** Besela, a dog.
- **Way of talking:** woofs, pants and growls (a sentence for each mood is in `README.md` and `web/app.js`).
- **Habit:** it growls ("GRRR!") whenever the guard dog barks, and the face turns Scared.

## D. Extra metric: zombie processes

A zombie is a process that has finished but whose parent has not collected its exit status. We count them with `ps -eo stat= | grep -c '^Z'`. We chose it because our VM has no temperature sensor, and the number is normally 0, so any rise is a clear signal that a program is not cleaning up. **Feverish** starts at 3 zombies.

Demo (it makes 3 zombies for 60 seconds):
```bash
python3 -c "import os,time; [os._exit(0) if os.fork()==0 else None for _ in range(3)]; time.sleep(60)" &
```

## E. Report style

`web/report.html` shows the last hour (or `?hours=3`, and so on). It has a green header band, four headline numbers (measurements, average CPU, peak CPU with its time, alerts), a summary table (now, lowest, average, highest), two line charts drawn as SVG in JavaScript (CPU, memory and disk; and load), and a table of the newest alerts with a count per type. It refreshes every 30 seconds, and it has print styles so it can be saved as a PDF.

## Other design choices

- **No Docker** (our TA told us not to use it). `./start.sh` starts five background processes (collector, alerts, brain, guard dog, web server). Each one has its own process group, PID file and log in `logs/`, and `./stop.sh` stops them all.
- **Security:** everything runs as a normal user, and the web server only listens on `127.0.0.1`.
- **One part, one branch:** `senses`, `face`, `brain`, `guard-dog`, merged into `main` by pull requests that another member reviews.
