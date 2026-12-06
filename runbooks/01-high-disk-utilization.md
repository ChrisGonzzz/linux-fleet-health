# Runbook 01: High Disk or Inode Utilization

**Trigger:** `disk` or `inodes` check returns `WARN` (>= 80%) or `CRIT` (>= 90%).  
**Impact:** Service crashes, failed log writes, database corruption, or inability to spawn processes.

## 1. Immediate Triage (Read-Only)
1. Confirm filesystem space and inode usage:
   ```bash
   df -hT
   df -ih
   ```
2. Locate top space-consuming directories on the affected mount (replace `/var` as needed):
   ```bash
   du -xhd1 /var | sort -hr | head -n 15
   ```
3. Check for large unlinked files still held open by running processes:
   ```bash
   lsof +L1 2>/dev/null | sort -k7 -nr | head -n 15
   ```

## 2. Root Cause & Remediation
- **Rotated/uncompressed logs in `/var/log`:**
  - Inspect `ls -lhS /var/log` and trigger log rotation: `sudo logrotate -f /etc/logrotate.conf`.
  - Vacuum systemd journal if oversized: `sudo journalctl --vacuum-size=500M`.
- **Deleted-but-open files (`lsof +L1`):**
  - Identify the PID holding the deleted file and gracefully reload/restart that service (`sudo systemctl reload <service>`).
- **Package cache or container artifacts:**
  - Debian/Ubuntu: `sudo apt-get clean`
  - Docker (if installed): `docker system df` and `docker image prune -f` (only after confirming unused images).
- **Inode exhaustion (`df -ih` near 100% with free space remaining):**
  - Find directories with excessive small files: `find /var -xdev -printf '%h\n' | sort | uniq -c | sort -nr | head -n 15`.

## 3. Verification
Re-run the automated check to confirm utilization dropped below `DISK_WARN_PCT`:
```bash
./bin/fleet-health.sh --quiet
```

## 4. Escalation Criteria
Escalate to **Infrastructure / Storage On-Call** if:
- Root (`/`) or database data volume remains `>= 90%` after safe cleanup.
- Growth rate indicates runaway application logging or a storage volume expansion is required.
- Attach: `df -hT`, `df -ih`, and top 10 lines of `du -xhd2` output.
