#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

log_file="${LOG_DIR}/00_collect_mac_state-${TIMESTAMP}.log"
exec > >(tee "$log_file") 2>&1

log "Collecting local macOS state"

partial_reasons=()
missing=()
for tool in tailscale ssh scp rsync git python3; do
  if ! have "$tool"; then
    missing+=("$tool")
  fi
done

if have python3; then
  identity_set local_mac.username "$(id -un)"
  identity_set local_mac.home "$HOME"
  identity_set local_mac.codex_workspace_root "$KIT_ROOT"
else
  partial_reasons+=("python3_missing_identity_not_written")
fi

if ! snapshot_command macos-sw_vers sw_vers; then
  partial_reasons+=("sw_vers_failed")
fi

if ! snapshot_command shell-env-redacted bash -c '
  env | LC_ALL=C sort | awk -F= '"'"'
    BEGIN {
      pattern = "(TOKEN|SECRET|PASS|PASSWORD|KEY|CRED|COOKIE|SESSION|AUTH|BEARER|PRIVATE|API[_-]?KEY)"
    }
    {
      key = $1
      value = substr($0, length(key) + 2)
      upper = toupper(key)
      if (upper ~ pattern) {
        print key "=<redacted>"
      } else {
        print key "=" value
      }
    }
  '"'"'
'; then
  partial_reasons+=("env_snapshot_failed")
fi

for tool in tailscale ssh scp rsync git python3; do
  if have "$tool"; then
    kv "TOOL_${tool}" "present"
  else
    kv "TOOL_${tool}" "missing"
    missing+=("$tool")
  fi
done

kv "LOCAL_USER" "$(id -un)"
kv "LOCAL_HOME" "$HOME"
kv "KIT_ROOT" "$KIT_ROOT"
kv "LOG_FILE" "$log_file"

if [ "${#missing[@]}" -gt 0 ]; then
  kv "MISSING_TOOLS" "$(IFS=,; echo "${missing[*]}")"
  partial_reasons+=("missing_tools")
else
  kv "MISSING_TOOLS" ""
fi

if [ "${#partial_reasons[@]}" -gt 0 ]; then
  kv "PARTIAL_REASONS" "$(IFS=,; echo "${partial_reasons[*]}")"
  partial "Mac baseline collected with partial results"
fi

kv "PARTIAL_REASONS" ""
pass "Mac baseline collected"
