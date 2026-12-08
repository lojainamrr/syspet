# Stress diary: CPU test

**Member:** Lojain Amr
**Team:** Lojain Amr, Karma Ahmed, Belal Ashraf
**Machine:** Oracle VirtualBox VM, Kali Linux, 7 CPU cores, 10232 MB RAM
**Username / hostname:** logyamr@logy
**Date:** 2026-12-08 (times below come from the VM clock, EST)

## Idle baseline (before the test)

| Metric | Idle value |
|---|---|
| CPU | 0 to 1 % |
| Memory | 9 % |
| Disk | 40 % |
| Load average | 0.07 to 0.08 |
| Temperature | 0 (the VM has no sensor) |
| Zombies | 0 |

## Commands

```bash
mv data/history.csv data/history-old.csv 2>/dev/null   # keep the old data apart
./collector/collect.sh 2 > /dev/null &                  # start the collector, one line every 2 s
date
sleep 30
date
timeout 120 nice -n 19 yes > /dev/null &                # one CPU stress process, stops after 120 s
date
sleep 30
pkill -f collect.sh                                     # stop the collector
cp data/history.csv evidence/stress-diary/cpu-test-history.csv
```

## Times (taken from the `ts` column of history.csv)

| Event | Time |
|---|---|
| Collector started | about 06:21:45 |
| Stress started | about 06:23:46 |
| Stress ended (120 s timeout) | about 06:25:46 |
| Collector stopped | about 06:27:41 |

## What happened

- CPU stayed at **13 to 15 %** for the whole stress period. The highest single reading was **23 %** (at about 06:24:03).
- The load average rose from 0.16 at the start of the stress to a peak of **1.07**, and fell slowly afterwards (0.58, then 0.35) because load is a smoothed average.
- Memory (9 %), disk (40 %), temperature (0) and zombies (0) did not change.
- When `yes` stopped, CPU went back to 0 to 1 % within a few seconds.

**Why only about 14 %?** The VM has 7 cores and one `yes` process fills one core. 100 % divided by 7 is about 14 %, which matches what we measured.

**What went wrong the first time:** in an earlier attempt we ran `yes` on all 7 cores. The VM froze and not responding, and that run was lost. For this run we used one process with `nice -n 19` (lowest priority) and `timeout 120` (it stops by itself), and the VM stayed responsive.

## History lines (from cpu-test-history.csv)

Calm:
```
1796728905,0,9,40,0.08,0,0
1796728907,0,9,40,0.08,0,0
1796728909,0,9,40,0.07,0,0
1796728911,0,9,40,0.07,0,0
1796728913,0,9,40,0.07,0,0
```

Under stress:
```
1796729026,13,9,40,0.16,0,0
1796729029,13,9,40,0.22,0,0
1796729031,13,9,40,0.22,0,0
1796729033,13,9,40,0.29,0,0
1796729035,14,9,40,0.29,0,0
1796729043,23,9,40,0.40,0,0
```

## Screenshots (username and hostname logyamr@logy visible)

- `Screenshot_2026-12-08_132416.png`: `tail -f history.csv` during the stress, CPU at 13 to 15
- `Screenshot_2026-12-08_132727.png`: the commands we ran, and CPU back to about 0 after the stress
- `Screenshot_2026-12-08_133113.png`: saving the history file into the evidence folder and filtering the busy lines

## Conclusion

Our VM idles at 0 to 1 % CPU (one reading of 5 % during recovery), and one busy core raises it to about 14 %. A "Tired" threshold of 70 % would never trigger without freezing the VM, so we choose a lower threshold from our own data: **Tired when CPU is 10 % or higher** (well above idle noise, below one busy core). This will be written in DESIGN.md.
