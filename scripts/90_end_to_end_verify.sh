#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

log_file="${LOG_DIR}/90_end_to_end_verify-${TIMESTAMP}.log"
report_file="${REPORT_DIR}/final-recovery-report.md"
exec > >(tee "$log_file") 2>&1

summary="PASS"
windows_ssh="NOT_RUN"
wsl_bash="NOT_RUN"
hermes_version_status="NOT_RUN"
hermes_config_status="NOT_RUN"
hermes_skills_status="NOT_RUN"
gateway_status="NOT_RUN"
codex_status="NOT_RUN"
hermes_chat_status="NOT_RUN"

optional_missing=()
user_required=()
failures=()
partials=()
evidence=()
last_snapshot=""
finished=0

require_single_line() {
  local label="$1"
  local value="$2"
  if [[ "$value" == *$'\n'* || "$value" == *$'\r'* ]]; then
    add_failure "${label} must be a single line"
    return 1
  fi
}

require_ssh_alias() {
  local label="$1"
  local value="$2"
  require_single_line "$label" "$value" || return 1
  if [[ ! "$value" =~ ^[A-Za-z0-9._-]+$ ]]; then
    add_failure "${label} contains characters unsafe for ssh invocation"
    return 1
  fi
}

require_distro_name() {
  local value="$1"
  require_single_line "remote_wsl.distro" "$value" || return 1
  if [[ ! "$value" =~ ^[A-Za-z0-9._+-]+$ ]]; then
    add_failure "remote_wsl.distro contains characters unsafe for WSL invocation"
    return 1
  fi
}

require_unit_name() {
  local value="$1"
  require_single_line "hermes.gateway_unit" "$value" || return 1
  if [[ ! "$value" =~ ^[A-Za-z0-9_.@:-]+[.]service$ ]]; then
    add_partial "Hermes gateway unit name is unsafe or invalid"
    return 1
  fi
}

add_failure() {
  local message="$1"
  failures+=("$message")
  summary="BLOCKED"
  kv "FAILURE" "$message"
}

add_partial() {
  local message="$1"
  partials+=("$message")
  if [ "$summary" = "PASS" ]; then
    summary="PARTIAL"
  fi
  kv "PARTIAL_GAP" "$message"
}

add_optional_missing() {
  local message="$1"
  optional_missing+=("$message")
  if [ "$summary" = "PASS" ]; then
    summary="PARTIAL"
  fi
  kv "OPTIONAL_MISSING" "$message"
}

add_user_required() {
  local message="$1"
  user_required+=("$message")
  if [ "$summary" = "PASS" ]; then
    summary="PARTIAL"
  fi
  kv "USER_ACTION_REQUIRED" "$message"
}

add_evidence() {
  local label="$1"
  local path="$2"
  evidence+=("${label}: ${path}")
  last_snapshot="$path"
  kv "$label" "$path"
}

snapshot_path() {
  local name="$1"
  if [[ ! "$name" =~ ^[A-Za-z0-9._-]+$ ]]; then
    add_failure "invalid snapshot name: ${name}"
    return 1
  fi
  printf '%s/%s-%s.txt\n' "$SNAPSHOT_DIR" "$name" "$TIMESTAMP"
}

remote_wsl() {
  local script="$1"
  local encoded
  encoded="$(python3 - "$distro" "${REMOTE_WSL_TIMEOUT_SECONDS:-120}" "$script" <<'PY'
import base64
import sys

distro = sys.argv[1].replace("'", "''")
timeout_seconds = sys.argv[2]
script_b64 = base64.b64encode(sys.argv[3].encode("utf-8")).decode("ascii")
command = (
    f"if command -v timeout >/dev/null 2>&1; then "
    f"printf %s {script_b64} | base64 -d | timeout {timeout_seconds}s bash; "
    f"else printf %s {script_b64} | base64 -d | bash; fi"
)
command = command.replace("'", "''")
powershell = (
    f"$Distro = '{distro}'; "
    f"$Command = '{command}'; "
    "& wsl.exe -d $Distro --cd '~' -e bash -lc $Command"
)
print(base64.b64encode(powershell.encode("utf-16-le")).decode("ascii"))
PY
)"
  ssh "${SSH_OPTIONS[@]}" "$alias_plain" "powershell.exe -NoLogo -NoProfile -EncodedCommand ${encoded}"
}

capture_remote_wsl() {
  local label="$1"
  local name="$2"
  local script="$3"
  local out
  out="$(snapshot_path "$name")" || return 1
  if remote_wsl "$script" >"$out" 2>&1; then
    add_evidence "$label" "$out"
    return 0
  fi
  add_evidence "$label" "$out"
  return 1
}

capture_local() {
  local label="$1"
  local name="$2"
  shift 2
  local out
  out="$(snapshot_path "$name")" || return 1
  if "$@" >"$out" 2>&1; then
    add_evidence "$label" "$out"
    return 0
  fi
  add_evidence "$label" "$out"
  return 1
}

identity_json() {
  python3 "${KIT_ROOT}/scripts/lib/identity.py" json all
}

write_report() {
  local identity_body
  local evidence_list
  local optional_missing_list
  local user_required_list
  local residual_risk_list
  identity_body="$(identity_json 2>/dev/null || printf '{}')"

  evidence_list="- none"
  if [ "${#evidence[@]}" -gt 0 ]; then
    evidence_list="$(printf -- '- %s\n' "${evidence[@]}")"
  fi

  optional_missing_list="- none"
  if [ "${#optional_missing[@]}" -gt 0 ]; then
    optional_missing_list="$(printf -- '- %s\n' "${optional_missing[@]}")"
  fi

  user_required_list="- none"
  if [ "${#user_required[@]}" -gt 0 ]; then
    user_required_list="$(printf -- '- %s\n' "${user_required[@]}")"
  fi

  residual_risk_list="- Hermes chat smoke can depend on available model credentials and network state.
- Gateway service shape may differ on non-systemd WSL distributions."
  if [ "${#partials[@]}" -gt 0 ]; then
    residual_risk_list="$(printf -- '- %s\n' "${partials[@]}")"$'\n'"${residual_risk_list}"
  fi
  if [ "${#failures[@]}" -gt 0 ]; then
    residual_risk_list="$(printf -- '- %s\n' "${failures[@]}")"$'\n'"${residual_risk_list}"
  fi

  cat >"$report_file" <<EOF
# Remote Agent Workflow Recovery Report

## Summary

${summary}

## Discovered Identity

\`\`\`json
${identity_body}
\`\`\`

## Restored Workflow

Mac Codex -> Tailscale -> SSH -> Windows OpenSSH -> WSL2 -> Hermes/Codex

## Verification Evidence

- Windows SSH: ${windows_ssh}
- WSL bash: ${wsl_bash}
- Hermes version: ${hermes_version_status}
- Hermes config check: ${hermes_config_status}
- Hermes skills list: ${hermes_skills_status}
- Hermes gateway service: ${gateway_status}
- Remote Codex CLI: ${codex_status}
- Hermes chat smoke: ${hermes_chat_status}
- SSH alias: ${alias_plain:-unknown}
- WSL distro: ${distro:-unknown}
- Log file: ${log_file}
${evidence_list}

## Changes Made

- This verifier made no persistent remote changes.
- Earlier bootstrap phases may have written a marker-bounded SSH config block, Hermes config settings, a SOUL policy block, or a constrained gateway Polkit rule.
- Runtime evidence was written only under ignored local recovery paths.

## Secrets Handling

No secret values are intentionally written by this verifier. It captures command output only; do not paste tokens, private keys, or credentials into prompts or command arguments.

## Optional Missing

${optional_missing_list}

## User Action Required

${user_required_list}

## Residual Risk

${residual_risk_list}
EOF
}

finish() {
  write_report
  finished=1
  kv "END_TO_END" "$summary"
  kv "REPORT_FILE" "$report_file"
  kv "LOG_FILE" "$log_file"

  case "$summary" in
    PASS)
      pass "End-to-end verification passed"
      ;;
    PARTIAL)
      partial "End-to-end verification finished with non-blocking gaps"
      ;;
    BLOCKED)
      printf 'RESULT=FAIL\n'
      exit 1
      ;;
    *)
      printf 'RESULT=FAIL\n'
      exit 1
      ;;
  esac
}

on_error() {
  local status="$?"
  local line="${1:-unknown}"
  if [ "$finished" != "1" ]; then
    summary="BLOCKED"
    failures+=("Unexpected verifier error at line ${line} with exit status ${status}.")
    write_report || true
    kv "END_TO_END" "$summary" || true
    kv "REPORT_FILE" "$report_file" || true
    kv "LOG_FILE" "$log_file" || true
    printf 'RESULT=FAIL\n'
  fi
  exit "$status"
}

on_signal() {
  local signal="$1"
  if [ "$finished" != "1" ]; then
    summary="BLOCKED"
    failures+=("Verifier interrupted by ${signal}; report written before exit.")
    write_report || true
    kv "END_TO_END" "$summary" || true
    kv "REPORT_FILE" "$report_file" || true
    kv "LOG_FILE" "$log_file" || true
    printf 'RESULT=FAIL\n'
  fi
  case "$signal" in
    INT) exit 130 ;;
    TERM) exit 143 ;;
    HUP) exit 129 ;;
    *) exit 1 ;;
  esac
}

trap 'on_error "$LINENO"' ERR
trap 'on_signal INT' INT
trap 'on_signal TERM' TERM
trap 'on_signal HUP' HUP

alias_plain="${SSH_ALIAS_PLAIN:-workbox-plain}"
distro="${WSL_DISTRO:-$(identity_get remote_wsl.distro)}"
gateway_unit="${HERMES_GATEWAY_UNIT:-$(identity_get hermes.gateway_unit)}"
gateway_unit="${gateway_unit:-hermes-gateway.service}"
SSH_OPTIONS=(-o BatchMode=yes -o ConnectTimeout=8 -o ServerAliveInterval=5 -o ServerAliveCountMax=2)

if ! require_ssh_alias "SSH_ALIAS_PLAIN" "$alias_plain"; then
  add_user_required "Set SSH_ALIAS_PLAIN to the validated Windows SSH alias from scripts/20_setup_ssh_workbox.sh."
  finish
fi

if [ -z "$distro" ]; then
  add_failure "No WSL distro in identity; run scripts/30_probe_windows_wsl.sh first."
  add_user_required "Run scripts/30_probe_windows_wsl.sh or set WSL_DISTRO to a discovered WSL distro name."
  finish
fi

if ! require_distro_name "$distro"; then
  add_user_required "Rerun WSL discovery; remote_wsl.distro must be a validated distro name."
  finish
fi

log "Running end-to-end verification through SSH alias ${alias_plain} and discovered WSL distro ${distro}"

if capture_local "WINDOWS_SSH_SNAPSHOT" "verify-windows-ssh" ssh "${SSH_OPTIONS[@]}" "$alias_plain" "echo WINDOWS_SSH_OK"; then
  if tr -d '\r' <"$last_snapshot" | grep -qx 'WINDOWS_SSH_OK'; then
    windows_ssh="PASS"
    kv "WINDOWS_SSH" "PASS"
  else
    windows_ssh="FAIL"
    add_failure "Windows SSH did not return the expected probe token."
  fi
else
  windows_ssh="FAIL"
  add_failure "Windows SSH probe failed for alias ${alias_plain}."
  add_user_required "Repair SSH authentication or rerun scripts/20_setup_ssh_workbox.sh."
  finish
fi

if capture_remote_wsl "WSL_BASH_SNAPSHOT" "verify-wsl-bash" "printf 'WSL_OK=%s\n' \"\$(uname -s)\""; then
  if tr -d '\r' <"$last_snapshot" | grep -qx 'WSL_OK=Linux'; then
    wsl_bash="PASS"
    kv "WSL_BASH" "PASS"
  else
    wsl_bash="FAIL"
    add_failure "WSL bash probe did not report Linux."
  fi
else
  wsl_bash="FAIL"
  add_failure "WSL bash probe failed for distro ${distro}."
  add_user_required "Repair WSL availability or rerun scripts/30_probe_windows_wsl.sh."
  finish
fi

if capture_remote_wsl "HERMES_VERSION_SNAPSHOT" "verify-hermes-version" "set -euo pipefail; command -v hermes; hermes --version 2>&1 | head -n 1"; then
  hermes_version_status="PASS"
  kv "HERMES_VERSION" "PASS"
else
  hermes_version_status="FAIL"
  add_failure "Hermes CLI was not found or hermes --version failed."
  add_user_required "Run scripts/40_bootstrap_hermes.sh after installing Hermes from official current documentation."
fi

if [ "$hermes_version_status" = "PASS" ] && capture_remote_wsl "HERMES_CONFIG_CHECK_SNAPSHOT" "verify-hermes-config" "hermes config check"; then
  hermes_config_status="PASS"
  kv "HERMES_CONFIG_CHECK" "PASS"
else
  hermes_config_status="FAIL"
  add_failure "Hermes config check failed."
  add_user_required "Run scripts/40_bootstrap_hermes.sh and inspect the config check snapshot."
fi

if [ "$hermes_version_status" = "PASS" ] && capture_remote_wsl "HERMES_SKILLS_LIST_SNAPSHOT" "verify-hermes-skills" "hermes skills list"; then
  hermes_skills_status="PASS"
  kv "HERMES_SKILLS_LIST" "PASS"
else
  hermes_skills_status="FAIL"
  add_failure "Hermes skills list failed."
  add_user_required "Run scripts/60_migrate_codex_skills_to_hermes.sh and inspect the skills snapshot."
fi

if require_unit_name "$gateway_unit"; then
  gateway_script="set -euo pipefail
if ! command -v systemctl >/dev/null 2>&1; then
  printf 'GATEWAY_SERVICE=systemctl-unavailable\n'
  exit 0
fi
if systemctl is-active '$gateway_unit' 2>/dev/null | grep -qx active; then
  printf 'GATEWAY_SERVICE=active\n'
elif systemctl --user is-active '$gateway_unit' 2>/dev/null | grep -qx active; then
  printf 'GATEWAY_SERVICE=active-user\n'
else
  printf 'GATEWAY_SERVICE=not-active\n'
  exit 1
fi"
  if capture_remote_wsl "GATEWAY_SERVICE_SNAPSHOT" "verify-hermes-gateway" "$gateway_script"; then
    gateway_status="$(tr -d '\r' <"$last_snapshot" | grep '^GATEWAY_SERVICE=' | head -n 1 | cut -d= -f2-)"
    kv "GATEWAY_SERVICE" "$gateway_status"
    if [ "$gateway_status" = "systemctl-unavailable" ]; then
      add_optional_missing "systemctl unavailable in WSL; gateway service verification skipped."
    fi
  else
    gateway_status="not-active"
    add_partial "Hermes gateway service is not active or not discoverable via systemctl."
    add_user_required "Run scripts/50_configure_hermes_gateway.sh if gateway restart control is required."
  fi
else
  gateway_status="invalid-unit"
  add_user_required "Set HERMES_GATEWAY_UNIT to a safe systemd service name or repair config/identity.yaml."
fi

if capture_remote_wsl "CODEX_VERSION_SNAPSHOT" "verify-codex-version" "set -euo pipefail; if command -v codex >/dev/null 2>&1; then codex --version; else printf 'CODEX_CLI=missing\n'; exit 3; fi"; then
  codex_status="PASS"
  kv "REMOTE_CODEX_CLI" "PASS"
else
  codex_status="OPTIONAL-MISSING"
  add_optional_missing "Remote Codex CLI is absent or unavailable in WSL."
fi

if [ "$hermes_version_status" = "PASS" ] && remote_wsl "hermes chat --help >/dev/null 2>&1"; then
  chat_token="HERMES_END_TO_END_SMOKE_OK"
  chat_script="set -euo pipefail
if ! command -v timeout >/dev/null 2>&1; then
  printf 'HERMES_CHAT_SMOKE=timeout-missing\n'
  exit 4
fi
timeout 30s bash -lc \"hermes chat -q 'Reply exactly: ${chat_token}' 2>/tmp/hermes-end-to-end-smoke.err\""
  if capture_remote_wsl "HERMES_CHAT_SMOKE_SNAPSHOT" "verify-hermes-chat" "$chat_script"; then
    remote_wsl "rm -f /tmp/hermes-end-to-end-smoke.err" >/dev/null 2>&1 || true
    chat_token_count="$(grep -F "$chat_token" "$last_snapshot" | wc -l | tr -d ' ')"
    if [ "${chat_token_count:-0}" -ge 2 ]; then
      hermes_chat_status="PASS"
      kv "HERMES_CHAT_SMOKE" "PASS"
    else
      hermes_chat_status="PARTIAL"
      add_partial "Hermes chat smoke ran but did not return the exact expected token."
    fi
  else
    remote_wsl "rm -f /tmp/hermes-end-to-end-smoke.err" >/dev/null 2>&1 || true
    hermes_chat_status="PARTIAL"
    add_partial "Hermes chat is supported but the bounded smoke test failed."
  fi
else
  hermes_chat_status="OPTIONAL-MISSING"
  add_optional_missing "Hermes chat command is unavailable or Hermes CLI is missing."
fi

finish
