# Runbook 02: Unhealthy Service State

**Trigger:** `systemd` or `service` check reports a failed unit or inactive watched service (`CRIT`).  
**Impact:** Degraded or unavailable host capability (SSH, Cron, logging, or application daemon).

## 1. Immediate Triage (Read-Only)
1. List all failed units and inspect the specific unit status:
   ```bash
   systemctl --failed
   sudo systemctl status <service-name> --no-pager -l
   ```
2. Pull recent logs for the failing unit:
   ```bash
   sudo journalctl -u <service-name> -n 100 --no-pager
   ```
3. Check for port conflicts or configuration syntax errors (examples):
   ```bash
   sudo ss -tulpn | grep <port>
   sudo sshd -t   # if ssh service failed
   ```

## 2. Root Cause & Remediation
- **Transient crash / OOM kill:**
  - Check `dmesg -T | grep -i oom` (follow Runbook 03 if OOM occurred).
  - Attempt a controlled restart: `sudo systemctl restart <service-name>`.
- **Configuration error after recent deploy/edit:**
  - Validate config syntax before restarting; roll back the recent config change if invalid.
- **Dependency or socket failure:**
  - Verify upstream dependencies (e.g., network, mounted volumes, database socket) are active before restarting.

## 3. Verification
Confirm the unit is `active (running)` and passes the fleet check:
```bash
systemctl is-active <service-name>
./bin/fleet-health.sh --quiet
```

## 4. Escalation Criteria
Escalate to **Service Owner / Platform On-Call** if:
- The service enters a crash loop (`auto-restart` failing repeatedly) after one clean restart attempt.
- Logs indicate missing secrets, corrupted state files, or binary/library mismatches.
- Attach: `systemctl status <service-name>` and last 50 lines of `journalctl -u <service-name>`.
