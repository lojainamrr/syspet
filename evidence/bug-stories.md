# Bug stories

## Bug 1: The VM froze during the CPU stress test

**Who:** Lojain Amr
**The real error:** the VM stopped responding ("not responding") while `yes > /dev/null` was running. We had to close it, and the test data was lost. (screenshot: `bug1-vm-freeze.png`)
**What we thought:** that the VM was broken or had too little RAM.
**What it really was:** we started `yes` on all 7 cores, so the VM had no CPU left for the desktop and the terminal.
**The fix:** run only one stress process at the lowest priority, and let it stop by itself:
```bash
timeout 120 nice -n 19 yes > /dev/null &
```
The VM stayed responsive and the test was recorded. A side effect: one process on 7 cores gives about 14 % CPU, so our "Tired" threshold had to be chosen from this real number (10 %), not from the 70 % example.

## Bug 2: Copy and paste did not work in the VM

**Who:** Lojain Amr
**The real error:** nothing could be pasted from Windows into the Kali terminal or into nano. (screenshot: `bug2-paste.png`)
**What we thought:** that the keyboard shortcuts were broken.
**What it really was:** a terminal does not use Ctrl+C and Ctrl+V (Ctrl+C stops a program), and the VirtualBox shared clipboard and Guest Additions were not set up.
**The fix:** use Ctrl+Shift+C and Ctrl+Shift+V, set Devices, Shared Clipboard, Bidirectional, and install Guest Additions (`sudo apt install -y virtualbox-guest-x11`, then reboot).

## Bug 3: "zsh: corrupt history file"

**Who:** Lojain Amr
**The real error:** (screenshot `Screenshot_2026-12-08_132416.png`, top line)
```
zsh: corrupt history file /home/logyamr/.zsh_history
```
**What we thought:** that something was wrong with our scripts.
**What it really was:** a warning from the shell, not from SysPet. The history file was probably damaged when the VM was closed while the terminal was still writing to it. It does not affect the collector.
**The fix:** move the damaged file aside so zsh creates a new one:
```bash
mv ~/.zsh_history ~/.zsh_history.bad
```
