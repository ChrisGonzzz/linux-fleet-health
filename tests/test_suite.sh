#!/usr/bin/env bash
# tests/test_suite.sh - Automated syntax, unit, and log-fixture tests

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
TMP_DIR=$(mktemp -d)
trap 'rm -rf "${TMP_DIR}"' EXIT

PASS=0
FAIL=0

assert_eq() {
  local expected="$1" actual="$2" label="$3"
  if [[ "${expected}" == "${actual}" ]]; then
    printf "[PASS] %s\n" "${label}"
    PASS=$((PASS + 1))
  else
    printf "[FAIL] %s (expected '%s', got '%s')\n" "${label}" "${expected}" "${actual}" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_contains() {
  local haystack="$1" needle="$2" label="$3"
  if printf '%s' "${haystack}" | grep -qF "${needle}"; then
    printf "[PASS] %s\n" "${label}"
    PASS=$((PASS + 1))
  else
    printf "[FAIL] %s (missing '%s')\n" "${label}" "${needle}" >&2
    FAIL=$((FAIL + 1))
  fi
}

echo "=== 1. Bash Syntax Validation (bash -n) ==="
while IFS= read -r -d '' sh_file; do
  if bash -n "${sh_file}"; then
    printf "[PASS] syntax: %s\n" "${sh_file#"${ROOT_DIR}/"}"
    PASS=$((PASS + 1))
  else
    printf "[FAIL] syntax: %s\n" "${sh_file#"${ROOT_DIR}/"}" >&2
    FAIL=$((FAIL + 1))
  fi
done < <(find "${ROOT_DIR}" -name '*.sh' -print0)

echo ""
echo "=== 2. CLI Help & Invalid Flag Handling ==="
help_out=$("${ROOT_DIR}/bin/fleet-health.sh" --help)
assert_contains "${help_out}" "Usage:" "help output shows usage"

set +e
"${ROOT_DIR}/bin/fleet-health.sh" --bad-flag >/dev/null 2>&1
rc=$?
set -e
assert_eq "3" "${rc}" "invalid flag returns exit code 3"

echo ""
echo "=== 3. Mock Log Fixture (CRITICAL OOM + Auth Spike) ==="
mkdir -p "${TMP_DIR}/logs"
cat > "${TMP_DIR}/logs/syslog" <<'EOF'
Dec  5 23:00:01 web-01 kernel: [1234.56] Out of memory: Killed process 4812 (python3) total-vm:2048000kB
Dec  5 23:01:12 web-01 app[900]: ERROR database connection timed out
EOF

cat > "${TMP_DIR}/logs/auth.log" <<'EOF'
Dec  5 23:02:01 web-01 sshd[111]: Failed password for invalid user admin from 203.0.113.10 port 51234 ssh2
Dec  5 23:02:03 web-01 sshd[112]: Failed password for invalid user root from 203.0.113.10 port 51235 ssh2
Dec  5 23:02:05 web-01 sshd[113]: Invalid user deploy from 203.0.113.10 port 51236
Dec  5 23:02:07 web-01 sshd[114]: Failed password for root from 203.0.113.10 port 51237 ssh2
Dec  5 23:02:09 web-01 sshd[115]: Failed password for root from 203.0.113.10 port 51238 ssh2
EOF

cat > "${TMP_DIR}/test.conf" <<'EOF'
DISK_WARN_PCT=99
DISK_CRIT_PCT=100
INODE_WARN_PCT=99
INODE_CRIT_PCT=100
LOAD_WARN_PER_CORE=100.0
LOAD_CRIT_PER_CORE=200.0
MEM_WARN_PCT=99
MEM_CRIT_PCT=100
ZOMBIE_WARN_COUNT=100
ZOMBIE_CRIT_COUNT=200
WATCHED_SERVICES=""
LOG_LOOKBACK_MINUTES=15
LOG_ERR_WARN_COUNT=1
LOG_ERR_CRIT_COUNT=10
LOG_AUTH_FAIL_WARN=5
LOG_AUTH_FAIL_CRIT=20
EOF

set +e
json_out=$("${ROOT_DIR}/bin/fleet-health.sh" --config "${TMP_DIR}/test.conf" --log-dir "${TMP_DIR}/logs" --json)
json_rc=$?
set -e

assert_eq "2" "${json_rc}" "OOM fixture triggers CRIT exit code 2"
assert_contains "${json_out}" '"status":"CRIT"' "JSON output reports CRIT status"
assert_contains "${json_out}" '"component":"oom"' "JSON output includes OOM finding"
assert_contains "${json_out}" '"component":"auth"' "JSON output includes auth failure finding"

echo ""
printf "Test Summary: %d passed, %d failed\n" "${PASS}" "${FAIL}"
[[ "${FAIL}" -eq 0 ]]
