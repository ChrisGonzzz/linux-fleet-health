#!/usr/bin/env bash
# lib/disk_check.sh - Filesystem space and inode utilization checks

check_disk_utilization() {
  log_section "Disk & Inode Utilization"

  local warn_pct="${DISK_WARN_PCT:-80}"
  local crit_pct="${DISK_CRIT_PCT:-90}"
  local iwarn_pct="${INODE_WARN_PCT:-80}"
  local icrit_pct="${INODE_CRIT_PCT:-90}"

  # Exclude pseudo/virtual filesystems
  local df_out
  df_out=$(df -P -T -x tmpfs -x devtmpfs -x squashfs -x overlay 2>/dev/null || df -P)

  local line fs fstype size used avail pct_raw pct mount
  while IFS= read -r line; do
    [[ "${line}" == Filesystem* ]] && continue
    [[ -z "${line}" ]] && continue

    # Handle both `df -P -T` (7 cols) and fallback `df -P` (6 cols)
    read -r fs col2 col3 col4 col5 col6 col7 <<< "${line}"
    if [[ -n "${col7:-}" ]]; then
      fstype="${col2}"; pct_raw="${col6}"; mount="${col7}"
    else
      fstype="unknown"; pct_raw="${col5}"; mount="${col6}"
    fi

    pct="${pct_raw%%%}"
    [[ "${pct}" =~ ^[0-9]+$ ]] || continue

    if [[ "${pct}" -ge "${crit_pct}" ]]; then
      log_finding "CRIT" "disk" "${mount} (${fs}, ${fstype}) at ${pct}% capacity (threshold: ${crit_pct}%) -> see runbooks/01-high-disk-utilization.md"
    elif [[ "${pct}" -ge "${warn_pct}" ]]; then
      log_finding "WARN" "disk" "${mount} (${fs}, ${fstype}) at ${pct}% capacity (threshold: ${warn_pct}%)"
    else
      log_finding "OK" "disk" "${mount} at ${pct}% capacity"
    fi
  done <<< "${df_out}"

  # Inode utilization check
  local df_i_out
  df_i_out=$(df -P -i -x tmpfs -x devtmpfs -x squashfs 2>/dev/null || df -P -i)
  while IFS= read -r line; do
    [[ "${line}" == Filesystem* ]] && continue
    [[ -z "${line}" ]] && continue
    read -r fs _ _ _ ipct_raw mount <<< "${line}"
    ipct="${ipct_raw%%%}"
    [[ "${ipct}" =~ ^[0-9]+$ ]] || continue

    if [[ "${ipct}" -ge "${icrit_pct}" ]]; then
      log_finding "CRIT" "inodes" "${mount} inode usage at ${ipct}% (threshold: ${icrit_pct}%) -> see runbooks/01-high-disk-utilization.md"
    elif [[ "${ipct}" -ge "${iwarn_pct}" ]]; then
      log_finding "WARN" "inodes" "${mount} inode usage at ${ipct}% (threshold: ${iwarn_pct}%)"
    fi
  done <<< "${df_i_out}"
}
