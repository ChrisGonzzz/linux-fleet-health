#!/usr/bin/env bash
# lib/process_check.sh - CPU load, memory pressure, zombie processes, and top consumers

check_processes_and_resources() {
  log_section "Processes, Load & Memory"

  local cores
  cores=$(nproc 2>/dev/null || grep -c '^processor' /proc/cpuinfo 2>/dev/null || echo 1)

  # 1. Load average vs CPU cores
  local load1 load5 load15
  if [[ -r /proc/loadavg ]]; then
    read -r load1 load5 load15 _ < /proc/loadavg
  else
    load1="0.00"; load5="0.00"; load15="0.00"
  fi

  local warn_load crit_load
  warn_load=$(awk -v c="${cores}" -v m="${LOAD_WARN_PER_CORE:-1.5}" 'BEGIN { printf "%.2f", c * m }')
  crit_load=$(awk -v c="${cores}" -v m="${LOAD_CRIT_PER_CORE:-2.5}" 'BEGIN { printf "%.2f", c * m }')

  if awk -v l="${load1}" -v c="${crit_load}" 'BEGIN { exit !(l >= c) }'; then
    log_finding "CRIT" "load" "1m load average ${load1} exceeds critical threshold ${crit_load} (${cores} cores) -> see runbooks/03-process-cpu-memory-spike.md"
  elif awk -v l="${load1}" -v w="${warn_load}" 'BEGIN { exit !(l >= w) }'; then
    log_finding "WARN" "load" "1m load average ${load1} exceeds warn threshold ${warn_load} (${cores} cores)"
  else
    log_finding "OK" "load" "load averages: ${load1} (1m), ${load5} (5m), ${load15} (15m) across ${cores} cores"
  fi

  # 2. Memory utilization from /proc/meminfo
  if [[ -r /proc/meminfo ]]; then
    local mem_total mem_avail mem_used_pct
    mem_total=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
    mem_avail=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)
    if [[ -n "${mem_total}" && "${mem_total}" -gt 0 && -n "${mem_avail}" ]]; then
      mem_used_pct=$(( (mem_total - mem_avail) * 100 / mem_total ))
      if [[ "${mem_used_pct}" -ge "${MEM_CRIT_PCT:-92}" ]]; then
        log_finding "CRIT" "memory" "RAM utilization at ${mem_used_pct}% (threshold: ${MEM_CRIT_PCT:-92}%) -> see runbooks/03-process-cpu-memory-spike.md"
      elif [[ "${mem_used_pct}" -ge "${MEM_WARN_PCT:-80}" ]]; then
        log_finding "WARN" "memory" "RAM utilization at ${mem_used_pct}% (threshold: ${MEM_WARN_PCT:-80}%)"
      else
        log_finding "OK" "memory" "RAM utilization at ${mem_used_pct}% ($(( mem_avail / 1024 )) MiB available)"
      fi
    fi
  fi

  # 3. Zombie process detection
  local zombies
  zombies=$(ps -eo stat= 2>/dev/null | awk '/^Z/ { count++ } END { print count+0 }')
  if [[ "${zombies}" -ge "${ZOMBIE_CRIT_COUNT:-10}" ]]; then
    log_finding "CRIT" "zombies" "${zombies} zombie processes detected -> see runbooks/03-process-cpu-memory-spike.md"
  elif [[ "${zombies}" -ge "${ZOMBIE_WARN_COUNT:-3}" ]]; then
    log_finding "WARN" "zombies" "${zombies} zombie processes detected"
  else
    log_finding "OK" "zombies" "${zombies} zombie processes"
  fi

  # 4. Top 3 CPU & Memory processes (informational)
  if [[ "${JSON_OUTPUT:-0}" -eq 0 && "${QUIET_MODE:-0}" -eq 0 ]]; then
    printf "  Top CPU consumers:\n"
    ps -eo pid,comm,%cpu,%mem --sort=-%cpu 2>/dev/null | head -n 4 | sed 's/^/    /'
  fi
}
