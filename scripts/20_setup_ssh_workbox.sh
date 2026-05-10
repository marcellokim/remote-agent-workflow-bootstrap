#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

log_file="${LOG_DIR}/20_setup_ssh_workbox-${TIMESTAMP}.log"
exec > >(tee "$log_file") 2>&1

marker_start="# BEGIN CODEX-HERMES-REMOTE-WORKFLOW"
marker_end="# END CODEX-HERMES-REMOTE-WORKFLOW"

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
  [[ "$value" =~ ^[A-Za-z0-9._-]+$ ]] || die "${label} contains characters unsafe for ssh config Host: ${value}"
}

require_ssh_token() {
  local label="$1"
  local value="$2"
  require_single_line "$label" "$value"
  [[ "$value" =~ ^[^[:space:]#]+$ ]] || die "${label} contains whitespace or comment characters unsafe for ssh config: ${value}"
}

host="$(identity_get tailscale.selected_host)"
[ -n "$host" ] || partial "No Tailscale host selected; run 10_discover_tailscale_targets.sh first"
require_ssh_token "tailscale.selected_host" "$host"

windows_user="${WINDOWS_USER:-}"
if [ -z "$windows_user" ]; then
  windows_user="$(identity_get remote_windows.username)"
fi
if [ -z "$windows_user" ]; then
  kv "USER_ACTION_REQUIRED" "remote_windows_username"
  kv "LOG_FILE" "$log_file"
  partial "Set WINDOWS_USER or config/identity.yaml remote_windows.username before SSH config setup"
fi
require_single_line "remote_windows.username" "$windows_user"
require_ssh_token "remote_windows.username" "$windows_user"

ssh_alias_plain="${SSH_ALIAS_PLAIN:-workbox-plain}"
ssh_alias_wsl="${SSH_ALIAS_WSL:-workbox}"
require_ssh_alias "SSH_ALIAS_PLAIN" "$ssh_alias_plain"
require_ssh_alias "SSH_ALIAS_WSL" "$ssh_alias_wsl"

ssh_port="${SSH_PORT:-$(identity_get remote_windows.ssh_port)}"
ssh_port="${ssh_port:-22}"
[[ "$ssh_port" =~ ^[0-9]+$ ]] || die "SSH_PORT must be numeric: ${ssh_port}"

ssh_dir="$HOME/.ssh"
identity_file="${SSH_IDENTITY_FILE:-${ssh_dir}/id_ed25519}"
require_ssh_token "SSH_IDENTITY_FILE" "$identity_file"

if [ "${DRY_RUN:-0}" = "1" ]; then
  kv "DRY_RUN" "1"
else
  mkdir -p "$ssh_dir"
  chmod 700 "$ssh_dir"
  if [ ! -f "$identity_file" ]; then
    if [ "${CREATE_SSH_KEY:-0}" != "1" ]; then
      kv "USER_ACTION_REQUIRED" "ssh_key_create"
      kv "SSH_IDENTITY_FILE" "$identity_file"
      kv "LOG_FILE" "$log_file"
      partial "SSH identity file missing; rerun with CREATE_SSH_KEY=1 after approving key creation"
    fi
    ssh-keygen -t ed25519 -f "$identity_file" -N "" -C "codex-hermes-remote-workflow-$(id -un)@$(hostname)"
    chmod 600 "$identity_file"
  fi
fi

wsl_distro="$(identity_get remote_wsl.distro)"
if [ -n "$wsl_distro" ]; then
  require_single_line "remote_wsl.distro" "$wsl_distro"
fi

template_file="${KIT_ROOT}/templates/ssh_config_block.template"
[ -f "$template_file" ] || die "Missing SSH config template: ${template_file}"

config_file="${SSH_CONFIG_FILE:-${ssh_dir}/config}"
backup_file="${config_file}.bak-${TIMESTAMP}"

rendered_block="$(python3 - "$template_file" "$ssh_alias_plain" "$ssh_alias_wsl" "$host" "$windows_user" "$ssh_port" "$identity_file" "$wsl_distro" <<'PY'
import base64
import sys
from pathlib import Path

template, alias_plain, alias_wsl, host, user, port, identity_file, distro = sys.argv[1:9]

if distro:
    escaped = distro.replace("'", "''")
    ps_script = (
        f"$Distro = '{escaped}'; "
        "& wsl.exe -d $Distro --cd '~' -e bash -lc 'tmux new -A -s hermes'"
    )
    encoded = base64.b64encode(ps_script.encode("utf-16-le")).decode("ascii")
    wsl_block = "\n".join(
        [
            "  RequestTTY yes",
            f"  RemoteCommand powershell.exe -NoLogo -NoProfile -EncodedCommand {encoded}",
        ]
    )
else:
    wsl_block = "\n".join(
        [
            "  # RequestTTY and RemoteCommand are deferred until scripts/30_probe_windows_wsl.sh",
            "  # discovers remote_wsl.distro. Re-run scripts/20_setup_ssh_workbox.sh after that probe.",
        ]
    )

text = Path(template).read_text()
replacements = {
    "{{SSH_ALIAS_PLAIN}}": alias_plain,
    "{{SSH_ALIAS_WSL}}": alias_wsl,
    "{{TAILSCALE_HOST}}": host,
    "{{WINDOWS_USER}}": user,
    "{{SSH_PORT}}": port,
    "{{IDENTITY_FILE}}": identity_file,
    "{{WSL_REMOTE_COMMAND_BLOCK}}": wsl_block,
}
for token, value in replacements.items():
    text = text.replace(token, value)
print(text.rstrip())
PY
)"

if [ "${DRY_RUN:-0}" = "1" ]; then
  printf '%s\n' "$rendered_block"
  kv "SSH_CONFIG_FILE" "$config_file"
  kv "SSH_CONFIG_BACKUP" "$backup_file"
  kv "LOG_FILE" "$log_file"
  pass "DRY_RUN rendered SSH aliases without editing ssh config"
fi

touch "$config_file"
chmod 600 "$config_file"
cp "$config_file" "$backup_file"

python3 - "$config_file" "$rendered_block" "$marker_start" "$marker_end" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
block = sys.argv[2].rstrip() + "\n"
start = sys.argv[3]
end = sys.argv[4]
text = path.read_text() if path.exists() else ""

start_count = text.count(start)
end_count = text.count(end)
if start_count != end_count:
    raise SystemExit(
        f"corrupt managed SSH block: {start_count} start marker(s), {end_count} end marker(s)"
    )
if start_count > 1:
    raise SystemExit(f"multiple managed SSH blocks found: {start_count}")

if start_count == 1:
    prefix, rest = text.split(start, 1)
    _, suffix = rest.split(end, 1)
    new_text = prefix.rstrip()
    if new_text:
        new_text += "\n\n"
    new_text += block
    if suffix.strip():
        new_text += "\n" + suffix.lstrip()
else:
    new_text = text.rstrip()
    if new_text:
        new_text += "\n\n"
    new_text += block

path.write_text(new_text)
PY

if ! ssh -F "$config_file" -G "$ssh_alias_plain" >/dev/null 2>"${SNAPSHOT_DIR}/ssh-config-check-${TIMESTAMP}.err"; then
  cat "${SNAPSHOT_DIR}/ssh-config-check-${TIMESTAMP}.err"
  kv "SSH_CONFIG_BACKUP" "$backup_file"
  kv "LOG_FILE" "$log_file"
  partial "SSH config syntax check failed after writing managed block"
fi

identity_set remote_windows.username "$windows_user"
identity_set remote_windows.ssh_port "$ssh_port"

if ssh -F "$config_file" -o BatchMode=yes -o ConnectTimeout=8 "$ssh_alias_plain" "echo WINDOWS_SSH_OK" | grep -q WINDOWS_SSH_OK; then
  kv "SSH_ALIAS_WORKBOX_PLAIN" "PASS"
else
  kv "SSH_ALIAS_WORKBOX_PLAIN" "FAIL"
  kv "SSH_CONFIG_BACKUP" "$backup_file"
  kv "LOG_FILE" "$log_file"
  partial "SSH alias written, but authentication or remote OpenSSH is not ready"
fi

kv "SSH_ALIAS_PLAIN" "$ssh_alias_plain"
kv "SSH_ALIAS_WSL" "$ssh_alias_wsl"
kv "SSH_CONFIG_BACKUP" "$backup_file"
kv "LOG_FILE" "$log_file"
if [ -n "$wsl_distro" ]; then
  kv "WSL_DISTRO" "$wsl_distro"
else
  kv "WSL_DISTRO" "deferred"
fi
pass "SSH aliases configured"
