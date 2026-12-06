#!/usr/bin/env bash
# cron/install-cron.sh - Idempotently install fleet-health cron jobs for the current user

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
LOG_DIR="${1:-/var/log/fleet-health}"
MARKER="# linux-fleet-health-managed"

if ! command -v crontab >/dev/null 2>&1; then
  echo "Error: 'crontab' command not found on this host." >&2
  exit 1
fi

mkdir -p "${LOG_DIR}" 2>/dev/null || {
  echo "Note: Could not create ${LOG_DIR} (try sudo or pass a writable directory as \$1)." >&2
  exit 1
}

EXISTING_CRON=$(crontab -l 2>/dev/null | grep -v "${MARKER}" || true)

NEW_ENTRIES=$(cat <<EOF
*/15 * * * * ${ROOT_DIR}/bin/fleet-health.sh --quiet --json >> ${LOG_DIR}/alerts.jsonl 2>&1 ${MARKER}
0 6 * * * ${ROOT_DIR}/bin/fleet-health.sh --no-color --output ${LOG_DIR}/daily-summary.log >/dev/null 2>&1 ${MARKER}
EOF
)

printf "%s\n%s\n" "${EXISTING_CRON}" "${NEW_ENTRIES}" | sed '/^$/d' | crontab -
echo "Installed fleet-health cron jobs pointing to ${ROOT_DIR} (logs: ${LOG_DIR})."
