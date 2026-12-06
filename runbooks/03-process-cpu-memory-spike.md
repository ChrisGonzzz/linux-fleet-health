# Runbook 03: Process, CPU, Memory, or OOM Spike

**Trigger:** `load`, `memory`, `zombies`, or `oom` check reports `WARN` or `CRIT`.  
**Impact:** High request latency, SSH sluggishness, or kernel OOM-killer terminating critical processes.

## 1. Immediate Triage (Read-Only)
1. Inspect load average, CPU breakdown (`%us`, `%sy`, `%wa` I/O wait), and memory:
   ```bash
   uptime
   free -h
   vmstat 1 5
   ```
2. Identify top CPU and memory consumers:
   ```bash
   ps -eo pid,ppid,user,stat,%cpu,%mem,comm --sort=-%cpu | head -n 15
   ps -eo pid,ppid,user,stat,%cpu,%mem,comm --sort=-%mem | head -n 15
   ```
3. Check for kernel OOM events:
   ```bash
   sudo dmesg -T | grep -iE 'oom|killed process' | tail -n 20
   ```

## 2. Root Cause & Remediation
- **Runaway process (high `%cpu` or `%mem`):**
  - Inspect what the process is doing (`lsof -p <PID>` or `cat /proc/<PID>/cmdline`).
  - If non-critical or stuck, send `SIGTERM` first (`kill -15 <PID>`), wait 10s, and use `SIGKILL` (`kill -9 <PID>`) only if unresponsive.
- **High I/O wait (`%wa` > 30% in `vmstat`):**
  - Check disk I/O saturation with `iostat -xz 1 3` or `iotop -o`.
- **Zombie processes (`Z` state):**
  - Zombies cannot be killed directly; inspect their parent PID (`ps -o ppid= -p <ZOMBIE_PID>`) and signal/restart the parent process if zombies continue accumulating.

## 3. Verification
Confirm load average and memory stabilize below warning thresholds:
```bash
./bin/fleet-health.sh --quiet
```

## 4. Escalation Criteria
Escalate to **Application / Systems Engineering** if:
- An OOM kill terminated a core production service.
- Memory utilization climbs monotonically after service restart (suspected memory leak).
- Attach: `free -h`, `ps` top 15 output, and relevant `dmesg` OOM lines.
