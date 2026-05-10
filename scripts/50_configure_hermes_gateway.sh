#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

log_file="${LOG_DIR}/50_configure_hermes_gateway-${TIMESTAMP}.log"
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

require_linux_user() {
  local value="$1"
  require_single_line "remote_wsl.linux_user" "$value"
  [[ "$value" =~ ^[A-Za-z_][A-Za-z0-9_-]*[$]?$ ]] || die "remote_wsl.linux_user is not safe for Polkit rendering: ${value}"
}

require_unit_name() {
  local value="$1"
  require_single_line "hermes.gateway_unit" "$value"
  [[ "$value" =~ ^[A-Za-z0-9_.@:-]+[.]service$ ]] || die "gateway unit is not a safe systemd service name: ${value}"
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

render_polkit_rule() {
  local user="$1"
  local unit_name="$2"
  local destination="$3"
  python3 - "$KIT_ROOT/templates/polkit_hermes_gateway.rules" "$user" "$unit_name" "$destination" <<'PY'
import sys
from pathlib import Path

template, user, unit, destination = sys.argv[1:5]
text = Path(template).read_text()
text = text.replace("{{WSL_USER}}", user).replace("{{GATEWAY_UNIT}}", unit)
Path(destination).write_text(text)
PY
}

validate_polkit_rule() {
  local rendered="$1"
  if grep -q '{{WSL_USER}}\|{{GATEWAY_UNIT}}' "$rendered"; then
    die "Rendered Polkit rule still contains template placeholders: ${rendered}"
  fi
  grep -q 'org.freedesktop.systemd1.manage-units' "$rendered" || die "Rendered Polkit rule does not target systemd manage-units"
  grep -q '\["start", "stop", "restart", "reload", "try-restart"\]' "$rendered" || die "Rendered Polkit rule verb allowlist is missing or changed"
}

alias_plain="${SSH_ALIAS_PLAIN:-workbox-plain}"
require_ssh_alias "SSH_ALIAS_PLAIN" "$alias_plain"

distro="${WSL_DISTRO:-$(identity_get remote_wsl.distro)}"
wsl_user="${WSL_USER:-$(identity_get remote_wsl.linux_user)}"
[ -n "$distro" ] || partial "No WSL distro in identity; run scripts/30_probe_windows_wsl.sh first"
[ -n "$wsl_user" ] || partial "No WSL user in identity; run scripts/30_probe_windows_wsl.sh first"
require_single_line "remote_wsl.distro" "$distro"
require_linux_user "$wsl_user"

unit="${HERMES_GATEWAY_UNIT:-$(identity_get hermes.gateway_unit)}"
unit="${unit:-hermes-gateway.service}"
require_unit_name "$unit"

template_file="${KIT_ROOT}/templates/polkit_hermes_gateway.rules"
[ -f "$template_file" ] || die "Missing Polkit template: ${template_file}"

if [ "${DRY_RUN:-0}" = "1" ] && [ -n "${HERMES_GATEWAY_UNIT_TYPE:-}" ]; then
  unit_type="$HERMES_GATEWAY_UNIT_TYPE"
  case "$unit_type" in
    system|user) ;;
    *) die "HERMES_GATEWAY_UNIT_TYPE must be system or user: ${unit_type}" ;;
  esac
elif remote_wsl "systemctl cat '$unit' >/dev/null 2>&1"; then
  unit_type="system"
elif remote_wsl "systemctl --user cat '$unit' >/dev/null 2>&1"; then
  unit_type="user"
else
  kv "LOG_FILE" "$log_file"
  partial "Hermes gateway service not found as system or user unit: ${unit}"
fi

if [ "${DRY_RUN:-0}" != "1" ]; then
  identity_set hermes.gateway_unit "$unit"
  identity_set hermes.gateway_unit_type "$unit_type"
fi

if [ "$unit_type" = "system" ]; then
  rendered="${SNAPSHOT_DIR}/polkit-hermes-gateway-${TIMESTAMP}.rules"
  render_polkit_rule "$wsl_user" "$unit" "$rendered"
  validate_polkit_rule "$rendered"
  kv "POLKIT_RULE_RENDERED" "$rendered"

  if [ "${DRY_RUN:-0}" = "1" ]; then
    kv "DRY_RUN" "1"
    kv "GATEWAY_UNIT" "$unit"
    kv "GATEWAY_UNIT_TYPE" "$unit_type"
    kv "LOG_FILE" "$log_file"
    pass "DRY_RUN rendered constrained Polkit rule without remote service writes"
  fi

  if ! remote_wsl "sudo -n true >/dev/null 2>&1"; then
    kv "USER_ACTION_REQUIRED" "sudo_for_polkit_rule_install"
    kv "GATEWAY_UNIT" "$unit"
    kv "GATEWAY_UNIT_TYPE" "$unit_type"
    kv "LOG_FILE" "$log_file"
    partial "System gateway unit requires sudo to install constrained Polkit rule"
  fi

  remote_tmp="/tmp/polkit-hermes-gateway-${TIMESTAMP}.rules"
  local_sha="$(python3 - "$rendered" <<'PY'
import hashlib
import sys
from pathlib import Path
print(hashlib.sha256(Path(sys.argv[1]).read_bytes()).hexdigest())
PY
)"
  remote_wsl "set -euo pipefail
cat > '$remote_tmp' <<'EOF'
$(cat "$rendered")
EOF
sudo install -m 0644 -o root -g root '$remote_tmp' /etc/polkit-1/rules.d/49-hermes-gateway.rules
rm -f '$remote_tmp'
python3 - <<'PY'
import hashlib
from pathlib import Path
expected = '$local_sha'
actual = hashlib.sha256(Path('/etc/polkit-1/rules.d/49-hermes-gateway.rules').read_bytes()).hexdigest()
raise SystemExit(0 if actual == expected else 1)
PY
if systemctl list-unit-files polkit.service >/dev/null 2>&1 || systemctl list-units polkit.service >/dev/null 2>&1; then
  sudo systemctl try-restart polkit.service >/dev/null 2>&1 || true
fi"

  if remote_wsl "systemctl restart '$unit' && systemctl is-active '$unit'" | grep -qx active; then
    kv "RESTART_PERMISSION" "PASS"
  else
    kv "GATEWAY_UNIT" "$unit"
    kv "GATEWAY_UNIT_TYPE" "$unit_type"
    kv "LOG_FILE" "$log_file"
    partial "Gateway restart permission still blocked or service did not become active"
  fi
else
  if [ "${DRY_RUN:-0}" = "1" ]; then
    kv "DRY_RUN" "1"
    kv "GATEWAY_UNIT" "$unit"
    kv "GATEWAY_UNIT_TYPE" "$unit_type"
    kv "LOG_FILE" "$log_file"
    pass "DRY_RUN discovered user gateway unit without remote service writes"
  fi

  if remote_wsl "systemctl --user restart '$unit' && systemctl --user is-active '$unit'" | grep -qx active; then
    kv "RESTART_PERMISSION" "PASS"
  else
    kv "GATEWAY_UNIT" "$unit"
    kv "GATEWAY_UNIT_TYPE" "$unit_type"
    kv "LOG_FILE" "$log_file"
    partial "User gateway restart failed or service did not become active"
  fi
fi

kv "GATEWAY_SERVICE" "active"
kv "GATEWAY_UNIT" "$unit"
kv "GATEWAY_UNIT_TYPE" "$unit_type"
kv "LOG_FILE" "$log_file"
pass "Hermes gateway service configured"
