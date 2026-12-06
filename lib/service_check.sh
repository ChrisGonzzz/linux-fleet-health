#!/usr/bin/env bash
# lib/service_check.sh - Inspect systemd/service states and flag unhealthy units

check_services() {
  log_section "Service Health"

  local services_list="${WATCHED_SERVICES:-ssh cron rsyslog}"

  # Detect if systemd is active as PID 1
  if require_cmd systemctl && [[ -d /run/systemd/system ]]; then
    # Check for any failed systemd units fleet-wide
    local failed_units
    failed_units=$(systemctl list-units --state=failed --no-legend --plain 2>/dev/null | awk '{print $1}')
    if [[ -n "${failed_units}" ]]; then
      local unit
      while IFS= read -r unit; do
        [[ -z "${unit}" ]] && continue
        log_finding "CRIT" "systemd" "unit '${unit}' is in failed state -> see runbooks/02-unhealthy-service-state.md"
      done <<< "${failed_units}"
    else
      log_finding "OK" "systemd" "no failed systemd units"
    fi

    # Check explicitly watched services
    local svc
    for svc in ${services_list}; do
      if systemctl is-active --quiet "${svc}" 2>/dev/null; then
        log_finding "OK" "service" "${svc} is active"
      elif systemctl list-unit-files "${svc}.service" --no-legend 2>/dev/null | grep -q "${svc}"; then
        log_finding "CRIT" "service" "${svc} is installed but NOT active -> see runbooks/02-unhealthy-service-state.md"
      else
        log_finding "WARN" "service" "${svc} unit not found on host"
      fi
    done
  else
    # Fallback for non-systemd environments (containers, SysVinit, minimal hosts)
    log_finding "INFO" "systemd" "systemd not active (PID 1 is $(ps -p 1 -o comm= 2>/dev/null || echo unknown)); checking process table"
    local svc
    for svc in ${services_list}; do
      if pgrep -x "${svc}" >/dev/null 2>&1 || pgrep -f "${svc}" >/dev/null 2>&1; then
        log_finding "OK" "service" "process matching '${svc}' is running"
      else
        log_finding "WARN" "service" "no running process found for watched service '${svc}'"
      fi
    done
  fi
}
