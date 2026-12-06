# Runbook 04: System & Authentication Log Anomalies

**Trigger:** `logs` or `auth` check reports `WARN` or `CRIT` error/auth-failure counts.  
**Impact:** Potential brute-force intrusion attempt, hardware/disk I/O degradation, or silent application failure.

## 1. Immediate Triage (Read-Only)
1. Summarize top error patterns in the last 30 minutes:
   ```bash
   sudo journalctl --since "30 minutes ago" -p err..emerg --no-pager | tail -n 50
   ```
2. Inspect failed SSH/authentication sources and targeted usernames:
   ```bash
   sudo grep -E "Failed password|Invalid user" /var/log/auth.log 2>/dev/null | tail -n 30
   ```
3. Check for kernel hardware or filesystem I/O errors:
   ```bash
   sudo dmesg -T --level=err,crit,alert,emerg | tail -n 30
   ```

## 2. Root Cause & Remediation
- **SSH brute-force / credential stuffing (`auth` spike):**
  - Verify SSH configuration enforces key-based auth (`PasswordAuthentication no` in `/etc/ssh/sshd_config`).
  - Confirm `fail2ban` or firewall rate-limiting is active; block offending source IPs if persistent.
- **Repeated application errors (`logs` spike):**
  - Group by unit/service (`journalctl --since "30m ago" -p err -o short-unit`) and pivot to Runbook 02 if a specific service is degraded.
- **Disk/Filesystem I/O errors (`I/O error`, `EXT4-fs error`):**
  - Do **not** ignore; check SMART health (`sudo smartctl -a /dev/sdX`) and prepare for host drain/replacement.

## 3. Verification
Re-run diagnostics after mitigation and confirm no new error bursts:
```bash
./bin/fleet-health.sh --quiet
```

## 4. Escalation Criteria
Escalate immediately to **Security On-Call** if:
- Failed auth spikes are followed by an unexpected `Accepted password/publickey` login from an unknown IP.
Escalate to **Infrastructure On-Call** if:
- Kernel logs show recurring `I/O error`, `nvme`, or filesystem corruption messages.
