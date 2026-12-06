#!/usr/bin/env bash
# lib/common.sh - Shared logging, status tracking, and utility helpers

# Exit / severity codes (monitoring-standard)
readonly EXIT_OK=0
readonly EXIT_WARN=1
readonly EXIT_CRIT=2
readonly EXIT_ERR=3

# Global worst status tracker
OVERALL_STATUS=${EXIT_OK}

# ANSI colors (disabled automatically when not a TTY or --no-color)
USE_COLOR=1
if [[ ! -t 1 ]]; then
  USE_COLOR=0
fi

color_code() {
  local level="$1"
  [[ "${USE_COLOR}" -eq 0 ]] && return 0
  case "${level}" in
    OK)   printf '\033[0;32m' ;;
    WARN) printf '\033[0;33m' ;;
    CRIT) printf '\033[0;31m' ;;
    INFO) printf '\033[0;36m' ;;
    BOLD) printf '\033[1m' ;;
    NC)   printf '\033[0m' ;;
  esac
}

update_overall_status() {
  local code="$1"
  if [[ "${code}" -gt "${OVERALL_STATUS}" ]]; then
    OVERALL_STATUS="${code}"
  fi
}

status_label() {
  case "$1" in
    0) printf "OK" ;;
    1) printf "WARN" ;;
    2) printf "CRIT" ;;
    *) printf "ERR" ;;
  esac
}

log_section() {
  local title="$1"
  if [[ "${JSON_OUTPUT:-0}" -eq 1 ]]; then
    return 0
  fi
  printf "\n%s=== %s ===%s\n" "$(color_code BOLD)" "${title}" "$(color_code NC)"
}

log_finding() {
  local level="$1"
  local component="$2"
  local message="$3"
  local code="${EXIT_OK}"

  case "${level}" in
    OK)   code="${EXIT_OK}" ;;
    WARN) code="${EXIT_WARN}" ;;
    CRIT) code="${EXIT_CRIT}" ;;
    *)    code="${EXIT_OK}" ;;
  esac

  update_overall_status "${code}"

  if [[ "${JSON_OUTPUT:-0}" -eq 1 ]]; then
    JSON_FINDINGS+=("$(printf '{"level":"%s","component":"%s","message":"%s"}' \
      "$(json_escape "${level}")" \
      "$(json_escape "${component}")" \
      "$(json_escape "${message}")")")
    return 0
  fi

  if [[ "${QUIET_MODE:-0}" -eq 1 && "${level}" == "OK" ]]; then
    return 0
  fi

  printf "[%s%-4s%s] %-12s %s\n" \
    "$(color_code "${level}")" "${level}" "$(color_code NC)" \
    "${component}" "${message}"
}

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/}"
  s="${s//$'\t'/\\t}"
  printf '%s' "${s}"
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1
}

utc_timestamp() {
  date -u +"%Y-%m-%dT%H:%M:%SZ"
}
