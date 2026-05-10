#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

log_file="${LOG_DIR}/30_probe_windows_wsl-${TIMESTAMP}.log"
exec > >(tee "$log_file") 2>&1

require_ssh_alias() {
  local label="$1"
  local value="$2"
  if [[ "$value" == *$'\n'* || "$value" == *$'\r'* || ! "$value" =~ ^[A-Za-z0-9._-]+$ ]]; then
    die "${label} contains characters unsafe for ssh invocation: ${value}"
  fi
}

alias_plain="${SSH_ALIAS_PLAIN:-workbox-plain}"
require_ssh_alias "SSH_ALIAS_PLAIN" "$alias_plain"

if ! ssh -o BatchMode=yes -o ConnectTimeout=8 "$alias_plain" "echo WINDOWS_SSH_OK" | grep -q WINDOWS_SSH_OK; then
  kv "LOG_FILE" "$log_file"
  partial "Windows SSH not ready for ${alias_plain}"
fi
kv "WINDOWS_SSH" "PASS"

wsl_list="${SNAPSHOT_DIR}/wsl-list-${TIMESTAMP}.txt"
if ! ssh "$alias_plain" "wsl.exe -l -v" >"$wsl_list" 2>&1; then
  cat "$wsl_list"
  kv "WSL_LIST" "$wsl_list"
  kv "LOG_FILE" "$log_file"
  partial "wsl.exe -l -v failed"
fi
cat "$wsl_list"

distro="$(python3 - "$wsl_list" <<'PY'
import re
import sys
from pathlib import Path

raw = Path(sys.argv[1]).read_bytes()
if raw.startswith(b"\xff\xfe") or raw.startswith(b"\xfe\xff"):
    text = raw.decode("utf-16", errors="ignore")
elif raw and raw[1::2].count(0) / max(len(raw[1::2]), 1) > 0.3:
    text = raw.decode("utf-16-le", errors="ignore")
else:
    for encoding in ("utf-8", "cp949", "latin-1"):
        try:
            text = raw.decode(encoding)
            break
        except UnicodeDecodeError:
            continue
    else:
        text = raw.decode("utf-8", errors="ignore")

text = text.replace("\x00", "").replace("\ufeff", "")
candidates = []
for line in text.splitlines():
    cleaned = line.replace("*", " ").strip()
    if not cleaned:
        continue
    lower = cleaned.lower()
    if lower.startswith("name") or lower.startswith("windows subsystem"):
        continue
    parts = re.split(r"\s{2,}", cleaned)
    name = parts[0].strip()
    if name and name not in candidates:
        candidates.append(name)

for name in candidates:
    if "ubuntu" in name.lower():
        print(name)
        raise SystemExit(0)
if candidates:
    print(candidates[0])
PY
)"

[ -n "$distro" ] || partial "No WSL distro found"

probe_out="${SNAPSHOT_DIR}/wsl-probe-${TIMESTAMP}.txt"
remote_cmd="$(python3 - "$distro" <<'PY'
import base64
import sys

distro = sys.argv[1]
escaped_distro = distro.replace("'", "''")
bash_script = r"""printf 'WSL_OK=%s\n' "$(uname -s)"
printf 'WSL_USER=%s\n' "$(whoami)"
printf 'WSL_HOME=%s\n' "$HOME"
"""
bash_b64 = base64.b64encode(bash_script.encode("utf-8")).decode("ascii")
command = f"printf %s {bash_b64} | base64 -d | bash"
escaped_command = command.replace("'", "''")
powershell = (
    f"$Distro = '{escaped_distro}'; "
    f"$Command = '{escaped_command}'; "
    "& wsl.exe -d $Distro --cd '~' -e bash -lc $Command"
)
encoded = base64.b64encode(powershell.encode("utf-16-le")).decode("ascii")
print(f"powershell.exe -NoLogo -NoProfile -EncodedCommand {encoded}")
PY
)"

if ! ssh "$alias_plain" "$remote_cmd" >"$probe_out" 2>&1; then
  cat "$probe_out"
  kv "WSL_DISTRO" "$distro"
  kv "WSL_PROBE" "$probe_out"
  kv "LOG_FILE" "$log_file"
  partial "WSL bash probe failed for ${distro}"
fi
cat "$probe_out"

grep -q '^WSL_OK=Linux' "$probe_out" || partial "WSL bash probe did not report Linux for ${distro}"
wsl_user="$(grep '^WSL_USER=' "$probe_out" | head -n 1 | cut -d= -f2-)"
wsl_home="$(grep '^WSL_HOME=' "$probe_out" | head -n 1 | cut -d= -f2-)"
[ -n "$wsl_user" ] || partial "WSL bash probe did not report linux user"
[ -n "$wsl_home" ] || partial "WSL bash probe did not report home"

identity_set remote_wsl.distro "$distro"
identity_set remote_wsl.linux_user "$wsl_user"
identity_set remote_wsl.home "$wsl_home"

kv "WSL_DISTRO" "$distro"
kv "WSL_USER" "$wsl_user"
kv "WSL_HOME" "$wsl_home"
kv "WSL_BASH" "PASS"
kv "WSL_LIST" "$wsl_list"
kv "WSL_PROBE" "$probe_out"
kv "LOG_FILE" "$log_file"
pass "Windows and WSL probe complete"
