# Guard dog test

**Member:** Lojainamrr
**Username / hostname:** logyamr@logy
**Date:** 2026-12-13 (times are from the VM clock)
**Times:** triggers started 06:43:15, checked 06:43:55

## What we did

```bash
./start.sh                    
                      # SysPet running, the guard dog has learned what is normal
bash evidence/guard-test.sh                         # this helper runs the three triggers below
python3 -m http.server 9999 --bind 127.0.0.1 & # dog 1: a new listening port
echo "/* guard dog test */" >> web/style.css        # dog 2: a watched file changes (put back afterwards)
sha256sum /dev/zero > /dev/null &                   # dog 3: an unknown busy program
```

## Result

| Dog | Trigger | Result |
|---|---|---|
| 1. Ports | new port 9999 | PASS: barked once |
| 2. Files | web/style.css changed | PASS: barked once |
| 3. Processes | sha256sum using a lot of CPU | PASS: barked once |

Alerts written to data/alerts.log during the test:
```
1797162199|security|new listening port: tcp 127.0.0.1:9999
1797162199|security|watched files changed: web/style.css 
1797162209|security|unknown process 'sha256sum' (pid 31704) is using 99.2% CPU
```

Mood seen on the page: ( Scarde for 5 minutes)

## Screenshot

![Guard dog test](guard-test.png)

## Conclusion

Each guard dog barked exactly once for its own trigger, with a clear reason, and the pet turned Scared. After the test we stopped the test programs and restored web/style.css.
