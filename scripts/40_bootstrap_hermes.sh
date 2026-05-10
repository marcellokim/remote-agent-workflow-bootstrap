#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

log_file="${LOG_DIR}/40_bootstrap_hermes-${TIMESTAMP}.log"
exec > >(tee "$log_file") 2>&1

require_single_line() {
  local label="$1"
  local value="$2"
  if [[ "$value" == *$'\n'* || "$value" == *$'\r'* ]]; then
    die "${label} must be a single line"
  fi
}

require_ssh_alias() {
  local label="$1"
  local value="$2"
  require_single_line "$label" "$value"
  [[ "$value" =~ ^[A-Za-z0-9._-]+$ ]] || die "${label} contains characters unsafe for ssh invocation: ${value}"
}

remote_wsl() {
  local script="$1"
  local encoded
  encoded="$(python3 - "$distro" "$script" <<'PY'
import base64
import sys

distro = sys.argv[1].replace("'", "''")
script_b64 = base64.b64encode(sys.argv[2].encode("utf-8")).decode("ascii")
command = f"printf %s {script_b64} | base64 -d | bash"
command = command.replace("'", "''")
powershell = (
    f"$Distro = '{distro}'; "
    f"$Command = '{command}'; "
    "& wsl.exe -d $Distro --cd '~' -e bash -lc $Command"
)
print(base64.b64encode(powershell.encode("utf-16-le")).decode("ascii"))
PY
)"
  ssh "$alias_plain" "powershell.exe -NoLogo -NoProfile -EncodedCommand ${encoded}"
}

alias_plain="${SSH_ALIAS_PLAIN:-workbox-plain}"
require_ssh_alias "SSH_ALIAS_PLAIN" "$alias_plain"

distro="$(identity_get remote_wsl.distro)"
[ -n "$distro" ] || partial "No WSL distro in identity; run scripts/30_probe_windows_wsl.sh first"
require_single_line "remote_wsl.distro" "$distro"

if ! remote_wsl "command -v hermes >/dev/null 2>&1"; then
  kv "USER_ACTION_REQUIRED" "install_hermes_from_official_current_docs"
  kv "LOG_FILE" "$log_file"
  partial "Hermes CLI missing; install Hermes using official current docs, then rerun this script"
fi

version="$(remote_wsl "hermes --version 2>/dev/null | head -n 1")"
kv "HERMES_VERSION" "$version"

remote_wsl "hermes config set updates.pre_update_backup true >/dev/null"
remote_wsl "hermes config set checkpoints.auto_prune true >/dev/null"
remote_wsl "hermes config set checkpoints.max_total_size_mb 500 >/dev/null"
remote_wsl "hermes config set checkpoints.max_file_size_mb 10 >/dev/null"

update_check="${SNAPSHOT_DIR}/hermes-update-check-${TIMESTAMP}.txt"
if ! remote_wsl "hermes update --check" >"$update_check" 2>&1; then
  cat "$update_check"
  kv "HERMES_UPDATE_CHECK" "$update_check"
  kv "LOG_FILE" "$log_file"
  partial "hermes update --check failed"
fi
cat "$update_check"

if grep -Eiq 'already up to date|up to date|no update available|no updates available' "$update_check"; then
  kv "HERMES_UPDATE" "not-needed"
elif grep -Eiq 'update available|new version|upgrade available|commits behind' "$update_check"; then
  kv "HERMES_UPDATE" "available"
  if remote_wsl "hermes update --help 2>&1 | grep -q -- '--backup'"; then
    remote_wsl "hermes update --backup --yes"
  else
    kv "HERMES_UPDATE_BACKUP_FLAG" "unavailable"
    remote_wsl "hermes update --yes"
  fi
else
  kv "HERMES_UPDATE" "not-detected"
fi

config_check="${SNAPSHOT_DIR}/hermes-config-check-${TIMESTAMP}.txt"
if ! remote_wsl "hermes config check" >"$config_check" 2>&1; then
  cat "$config_check"
  kv "HERMES_CONFIG_CHECK" "$config_check"
  kv "LOG_FILE" "$log_file"
  partial "hermes config check failed"
fi
cat "$config_check"

hermes_path="$(remote_wsl "command -v hermes")"
hermes_home="$(remote_wsl "python3 - <<'PY'
from pathlib import Path
print(Path.home() / '.hermes')
PY")"

identity_set hermes.cli_path "$hermes_path"
identity_set hermes.home "$hermes_home"
identity_set hermes.config_path "${hermes_home}/config.yaml"

kv "HERMES_CLI" "$hermes_path"
kv "HERMES_HOME" "$hermes_home"
kv "HERMES_CONFIG" "PASS"
kv "HERMES_UPDATE_CHECK" "$update_check"
kv "HERMES_CONFIG_CHECK" "$config_check"
kv "LOG_FILE" "$log_file"
pass "Hermes bootstrapped or repaired"
