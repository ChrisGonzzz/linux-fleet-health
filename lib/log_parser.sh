#!/usr/bin/env bash
# lib/log_parser.sh - Parse system and auth logs for errors, OOM kills, and auth failures

check_system_logs() {
  log_section "System & Auth Log Diagnostics"

  local lookback="${LOG_LOOKBACK_MINUTES:-15}"
  local err_warn="${LOG_ERR_WARN_COUNT:-10}"
  local err_crit="${LOG_ERR_CRIT_COUNT:-50}"
  local auth_warn="${LOG_AUTH_FAIL_WARN:-5}"
  local auth_crit="${LOG_AUTH_FAIL_CRIT:-20}"
  local log_dir="${CUSTOM_LOG_DIR:-/var/log}"

  local sys_err_count=0
  local oom_count=0
  local auth_fail_count=0
  local source_desc=""

  # Prefer journalctl if systemd journal is available and readable
  if [[ -z "${CUSTOM_LOG_DIR:-}" ]] && require_cmd journalctl && [[ -d /run/systemd/journal || -d /var/log/journal ]]; then
    source_desc="journalctl (last ${lookback}m)"
    local j_out
    if j_out=$(journalctl --since "${lookback} minutes ago" --no-pager -p err..emerg 2>/dev/null); then
      sys_err_count=$(printf '%s\n' "${j_out}" | grep -cE '.+' || true)
      oom_count=$(printf '%s\n' "${j_out}" | grep -ciE 'Out of memory|oom-killer|Killed process' || true)
    fi
    auth_fail_count=$(journalctl --since "${lookback} minutes ago" --no-pager -u ssh -u sshd 2>/dev/null \
      | grep -ciE 'Failed password|Invalid user|authentication failure' || true)
  else
    # File-based log parsing (/var/log/syslog, /var/log/messages, /var/log/auth.log)
    local sys_log=""
    for candidate in "${log_dir}/syslog" "${log_dir}/messages"; do
      if [[ -r "${candidate}" ]]; then
        sys_log="${candidate}"
        break
      fi
    done

    local auth_log=""
    for candidate in "${log_dir}/auth.log" "${log_dir}/secure"; do
      if [[ -r "${candidate}" ]]; then
        auth_log="${candidate}"
        break
      fi
    done

    if [[ -n "${sys_log}" ]]; then
      source_desc="${sys_log}"
      # Inspect recent tail (last 2000 lines) for high-severity patterns
      local recent_sys
      recent_sys=$(tail -n 2000 "${sys_log}" 2>/dev/null || true)
      sys_err_count=$(printf '%s\n' "${recent_sys}" | grep -ciE '\b(ERROR|CRIT|CRITICAL|EMERG|PANIC|I/O error|segfault)\b' || true)
      oom_count=$(printf '%s\n' "${recent_sys}" | grep -ciE 'Out of memory|oom-killer|Killed process' || true)
    fi

    if [[ -n "${auth_log}" ]]; then
      source_desc="${source_desc:+${source_desc}, }${auth_log}"
      auth_fail_count=$(tail -n 2000 "${auth_log}" 2>/dev/null \
        | grep -ciE 'Failed password|Invalid user|authentication failure' || true)
    fi
  fi

  if [[ -z "${source_desc}" ]]; then
    log_finding "WARN" "logs" "no readable system or auth logs found in ${log_dir} (run with sudo or --log-dir)"
    return 0
  fi

  # Evaluate system errors
  if [[ "${sys_err_count}" -ge "${err_crit}" ]]; then
    log_finding "CRIT" "logs" "${sys_err_count} error events in ${source_desc} (threshold: ${err_crit}) -> see runbooks/04-system-log-anomalies.md"
  elif [[ "${sys_err_count}" -ge "${err_warn}" ]]; then
    log_finding "WARN" "logs" "${sys_err_count} error events in ${source_desc} (threshold: ${err_warn})"
  else
    log_finding "OK" "logs" "${sys_err_count} error events in ${source_desc}"
  fi

  # Evaluate OOM kills
  if [[ "${oom_count}" -gt 0 ]]; then
    log_finding "CRIT" "oom" "${oom_count} OOM-killer events detected -> see runbooks/03-process-cpu-memory-spike.md"
  else
    log_finding "OK" "oom" "0 OOM-killer events"
  fi

  # Evaluate auth failures
  if [[ "${auth_fail_count}" -ge "${auth_crit}" ]]; then
    log_finding "CRIT" "auth" "${auth_fail_count} failed auth attempts (threshold: ${auth_crit}) -> see runbooks/04-system-log-anomalies.md"
  elif [[ "${auth_fail_count}" -ge "${auth_warn}" ]]; then
    log_finding "WARN" "auth" "${auth_fail_count} failed auth attempts (threshold: ${auth_warn})"
  else
    log_finding "OK" "auth" "${auth_fail_count} failed auth attempts"
  fi
}
