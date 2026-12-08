# AI use log

Team: Lojain Amr, Karma Ahmed, Belal Ashraf
Tool used: Claude (Anthropic)

| Date | What we asked | What we kept | What we changed |
|---|---|---|---|
| 2026-12-08 | How to run SysPet without Docker, and what a start script is | The plan and the idea of `start.sh` / `stop.sh` | Our TA confirmed no Docker, so we follow the start-script plan |
| 2026-12-08 | Write the collector script and explain it | `collector/collect.sh` | Tested on our Kali VM (7 cores); extra metric is zombie count |
| 2026-12-08 | What a CPU tick, a zombie process and the CSV columns are | The explanations, to understand the code | We use them to explain the collector in our own words |
| 2026-12-08 | How to run the script and use Git and GitHub step by step | The step-by-step commands | Adapted to our own repository and branches |
| 2026-12-08 | How to run the CPU stress test and fix VM freezing and copy/paste | `timeout 120 nice -n 19 yes` and the clipboard fixes | We ran one process instead of all 7 cores |
| 2026-12-08 | Templates for the evidence files | The file structure | Filled in with our own numbers, screenshots and bugs |
