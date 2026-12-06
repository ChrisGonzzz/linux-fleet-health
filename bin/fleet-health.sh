#!/usr/bin/env bash
# bin/fleet-health.sh - Linux Fleet Health & Log Diagnostics Automation CLI

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

# Default runtime options
CONFIG_FILE="${ROOT_DIR}/config/thresholds.conf"
JSON_OUTPUT=0
QUIET_MODE=0
CUSTOM_LOG_DIR=""
REPORT_FILE=""
JSON_FINDINGS=()

# Load shared helpers and check modules
# shellcheck source=../lib/common.sh
source "${ROOT_DIR}/lib/common.sh"
# shellcheck source=../lib/disk_check.sh
source "${ROOT_DIR}/lib/disk_check.sh"
# shellcheck source=../lib/process_check.sh
source "${ROOT_DIR}/lib/process_check.sh"
# shellcheck source=../lib/service_check.sh
source "${ROOT_DIR}/lib/service_check.sh"
# shellcheck source=../lib/log_parser.sh
source "${ROOT_DIR}/lib/log_parser.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Modular Linux host health & log diagnostics tool.

Options:
  -c, --config <path>       Path to thresholds config (default: config/thresholds.conf)
  -l, --log-dir <path>      Override system log directory (useful for testing/archives)
  -o, --output <path>       Write report output to file in addition to stdout
  -j, --json                Emit machine-readable JSON summary
  -q, --quiet               Show only WARN and CRIT findings
      --no-color            Disable ANSI color output
  -h, --help                Show this help message

Exit Codes:
  0  OK (all checks healthy)
  1  WARN (non-critical threshold exceeded)
  2  CRIT (critical threshold or service failure detected)
  3  ERR (invalid arguments or missing config)
EOF
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -c|--config)
        [[ -z "${2:-}" ]] && { echo "Missing value for $1" >&2; exit "${EXIT_ERR}"; }
        CONFIG_FILE="$2"; shift 2 ;;
      -l|--log-dir)
        [[ -z "${2:-}" ]] && { echo "Missing value for $1" >&2; exit "${EXIT_ERR}"; }
        CUSTOM_LOG_DIR="$2"; shift 2 ;;
      -o|--output)
        [[ -z "${2:-}" ]] && { echo "Missing value for $1" >&2; exit "${EXIT_ERR}"; }
        REPORT_FILE="$2"; shift 2 ;;
      -j|--json)
        JSON_OUTPUT=1; USE_COLOR=0; shift ;;
      -q|--quiet)
        QUIET_MODE=1; shift ;;
      --no-color)
        USE_COLOR=0; shift ;;
      -h|--help)
        usage; exit "${EXIT_OK}" ;;
      *)
        echo "Unknown option: $1" >&2
        usage >&2
        exit "${EXIT_ERR}" ;;
    esac
  done
}

emit_report() {
  local host ts status_str
  host=$(hostname -f 2>/dev/null || hostname 2>/dev/null || echo "unknown-host")
  ts=$(utc_timestamp)

  if [[ "${JSON_OUTPUT}" -eq 0 ]]; then
    printf "%sLinux Fleet Health Report%s\n" "$(color_code BOLD)" "$(color_code NC)"
    printf "Host: %s | Timestamp: %s\n" "${host}" "${ts}"
  fi

  check_disk_utilization
  check_processes_and_resources
  check_services
  check_system_logs

  status_str=$(status_label "${OVERALL_STATUS}")

  if [[ "${JSON_OUTPUT}" -eq 1 ]]; then
    local joined=""
    if [[ ${#JSON_FINDINGS[@]} -gt 0 ]]; then
      local IFS=","
      joined="${JSON_FINDINGS[*]}"
    fi
    printf '{"host":"%s","timestamp":"%s","status":"%s","exit_code":%d,"findings":[%s]}\n' \
      "$(json_escape "${host}")" \
      "$(json_escape "${ts}")" \
      "${status_str}" \
      "${OVERALL_STATUS}" \
      "${joined}"
  else
    printf "\n%sOverall Status:%s %s%s%s (exit %d)\n" \
      "$(color_code BOLD)" "$(color_code NC)" \
      "$(color_code "${status_str}")" "${status_str}" "$(color_code NC)" \
      "${OVERALL_STATUS}"
  fi
}

main() {
  parse_args "$@"

  if [[ ! -r "${CONFIG_FILE}" ]]; then
    echo "Error: Config file not readable: ${CONFIG_FILE}" >&2
    exit "${EXIT_ERR}"
  fi
  # shellcheck source=../config/thresholds.conf
  source "${CONFIG_FILE}"

  if [[ -n "${REPORT_FILE}" ]]; then
    mkdir -p "$(dirname "${REPORT_FILE}")"
    emit_report | tee "${REPORT_FILE}"
  else
    emit_report
  fi

  exit "${OVERALL_STATUS}"
}

main "$@"
