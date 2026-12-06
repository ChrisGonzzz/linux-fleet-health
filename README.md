# Linux Fleet Health & Log Diagnostics Automation

Modular Bash automation for inspecting Linux host health—disk/inode utilization, CPU load, memory pressure, zombie processes, service states, and system/auth logs—paired with concise Markdown incident-response runbooks and Cron scheduling.

## Project Structure

```text
linux-fleet-health/
├── bin/
│   └── fleet-health.sh                # Main CLI orchestrator (--json, --quiet, --output)
├── config/
│   └── thresholds.conf                # Tunable warning/critical thresholds & watched services
├── cron/
│   ├── fleet-health.cron              # Sample 15-minute & daily Cron schedule
│   └── install-cron.sh                # Idempotent Cron installer
├── lib/
│   ├── common.sh                      # Shared logging, ANSI/JSON formatting, exit codes
│   ├── disk_check.sh                  # Filesystem capacity & inode checks (df -P / df -i)
│   ├── log_parser.sh                  # journalctl & /var/log/{syslog,messages,auth.log} parser
│   ├── process_check.sh               # Load average, /proc/meminfo, zombies, top CPU consumers
│   └── service_check.sh               # systemd failed-unit & watched service checks (with pgrep fallback)
├── runbooks/
│   ├── 01-high-disk-utilization.md    # Disk & inode triage, cleanup, and escalation
│   ├── 02-unhealthy-service-state.md  # Failed systemd unit triage and recovery
│   ├── 03-process-cpu-memory-spike.md # High load, memory pressure, zombie, and OOM triage
│   └── 04-system-log-anomalies.md     # Auth brute-force, app error bursts, and I/O error triage
└── tests/
    └── test_suite.sh                  # Syntax checks + mock log-fixture verification
```

## Quick Start

```bash
chmod +x bin/fleet-health.sh cron/install-cron.sh tests/test_suite.sh
./bin/fleet-health.sh
```

### CLI Options

| Flag | Description |
| :--- | :--- |
| `-c, --config <path>` | Override `config/thresholds.conf` |
| `-l, --log-dir <path>` | Parse logs from a custom directory (useful for archives/testing) |
| `-o, --output <path>` | Tee report output to a file |
| `-j, --json` | Emit single-line JSON summary for log shippers/alerting |
| `-q, --quiet` | Suppress `OK` lines; print only `WARN` and `CRIT` findings |
| `--no-color` | Disable ANSI colors |

### Exit Codes

- `0` — `OK`: All checks within thresholds
- `1` — `WARN`: Non-critical threshold exceeded
- `2` — `CRIT`: Critical threshold, OOM event, or failed service detected
- `3` — `ERR`: Invalid CLI arguments or unreadable config

## Automated Cron Setup

Install the 15-minute JSON alert check and daily 06:00 UTC diagnostic snapshot:

```bash
sudo ./cron/install-cron.sh /var/log/fleet-health
```

## Running Tests

```bash
./tests/test_suite.sh
```
