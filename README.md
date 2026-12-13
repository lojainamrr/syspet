# Besela: SysPet

**Your computer has feelings.**
SysPet turns the health of a computer into a dog that lives on a web page. Besela is happy when the machine is healthy, tired when the CPU works hard, hungry when the disk fills up, feverish when something is too hot or wrong inside, scared when the guard dog finds something suspicious, worried when the brain predicts trouble, and asleep when the machine is quiet.

Project 12 (Operating Systems), Arab Academy for Science, Technology & Maritime Transport.
Teaching assistant: Eng. Mostafa Elshenawy.

## Team and who owns what

| Part | Owner | Branch | Files |
|---|---|---|---|
| The senses (collect and log) | Lojain Amr | `senses` | `collector/collect.sh`, `collector/alert.sh` |
| The face and skeleton (assemble) | Karma Ahmed | `face` | `web/` (page and report), `start.sh`, `stop.sh`, `README.md` |
| The brain (predict) | Belal Ashraf | `brain` | `brain/predict.sh` |
| The guard dog (protect) | Lojain Amr | `guard-dog` | `guard/guard.sh` |

Lojain owns two parts because the team has three members. Every member must be able to explain every part.

## Our creature: Besela the dog

Besela is a dog drawn in ASCII. The face changes with the mood (here is the happy one):

```
 U\_____/U
  | ^ ^ |
  |  w  |
   \___/
```

| Mood | Eyes and extras | Drawn by |
|---|---|---|
| Happy | `^ ^` | Lojain Amr |
| Tired | `- -` and a `z` | Lojain Amr |
| Hungry | `o o` and a `~` (drool) | Karma Ahmed |
| Feverish | `> <` and a sweat drop | Karma Ahmed |
| Scared | `O O` and a `!` | Belal Ashraf |
| Worried | `. .` and a `?` | Belal Ashraf |
| Sleeping | `u u` and `zZz` | Belal Ashraf |

Personality: Besela talks like a dog (woofs, pants and growls). Habit: it growls whenever the guard dog barks.

## The seven moods

| Mood | When | Set by |
|---|---|---|
| Scared | the guard dog wrote a `security` alert in the last 5 minutes | guard dog |
| Feverish | temperature is 80 C or more, or 3 or more zombie processes (our VM has no temperature sensor) | senses |
| Hungry | disk is 85 % full or more | senses |
| Tired | CPU is 10 % or more, or the load average is 0.8 or more | senses |
| Worried | the brain predicts trouble in the next 30 minutes | brain |
| Sleeping | CPU averaged under 3 % over the last 60 measurements | face |
| Happy | none of the above | face |

If several apply, the first one in the table wins. The thresholds come from our stress diary (see `evidence/`): our VM idles at 0 to 1 % CPU, and one busy core gives about 14 %. They are written in three places that must match: `collector/alert.sh`, `web/app.js` and `DESIGN.md`.

## How to run it

**Needs:** Linux (we use Kali in VirtualBox), `bash`, `awk`, `python3`, `ss` (package `iproute2`), `sha256sum` and `ps`. No Docker (our TA told us not to use it).

```bash
git clone https://github.com/lojainamrr/syspet.git
cd syspet
chmod +x start.sh stop.sh collector/*.sh brain/*.sh guard/*.sh
./start.sh
```

Open **http://localhost:8080**. The report is at **http://localhost:8080/report.html**.

```bash
./stop.sh                    # stops everything
PORT=9000 ./start.sh         # use another port if 8080 is busy
cat logs/collector.log       # each service writes its own log in logs/
```

`start.sh` starts five background processes: the collector, the alert script, the brain (every 30 seconds), the guard dog and the web server. Run it as a normal user, never with `sudo`.

## Try the moods (the demo)

| Mood | What to do |
|---|---|
| Tired | `timeout 120 nice -n 19 yes > /dev/null &` |
| Scared | `python3 -m http.server 9999 --bind 127.0.0.1 &` (a new port), or `sha256sum /dev/zero > /dev/null &` (an unknown busy process) |
| Worried | `echo "WORRIED: test" > data/prediction.txt` (the brain replaces it within 30 seconds) |
| Sleeping | leave the machine alone for about 5 minutes |
| Any face | open the page and click one of the **Preview moods** buttons |

## How the parts fit together

```
collector/collect.sh --> data/history.csv --+--> collector/alert.sh --> data/alerts.log --+
                                            +--> brain/predict.sh  --> data/prediction.txt |--> web/ (page + report)
guard/guard.sh -----------------------------------------> data/alerts.log ---------------+
```

```
syspet/
├── collector/   collect.sh (senses), alert.sh (alerts)
├── brain/       predict.sh
├── guard/       guard.sh
├── web/         index.html, style.css, app.js, report.html
├── data/        created at run time (history.csv, alerts.log, prediction.txt)
├── start.sh  stop.sh
├── DESIGN.md  AI_LOG.md  README.md
└── evidence/    stress-diary/, bug-stories.md, decisions.md
```

**Data formats**
- `data/history.csv`: `ts,cpu,mem,disk,load,temp,extra` (unix time, CPU %, memory %, disk %, 1-minute load, temperature in C or 0, zombie processes).
- `data/alerts.log`: one line per alert, `ts|type|reason`.
- `data/prediction.txt`: one line that starts with `OK`, `WORRIED`, `LEARNING` or `WAITING`.

## Security notes

- Everything runs as a normal user, and the web server only listens on `127.0.0.1`.
- The guard dog watches new listening ports, changed files (`sha256sum`) and unknown busy processes. It learns what is normal when SysPet starts.
- Without Docker there are no containers to harden, so these two measures replace "non-root, read-only containers".

## Git and evidence

- One branch per part (`senses`, `face`, `brain`, `guard-dog`), merged into `main` through pull requests that another member reviews.
- `evidence/` holds our stress diaries, bug stories and decision log. `AI_LOG.md` records every use of AI.
