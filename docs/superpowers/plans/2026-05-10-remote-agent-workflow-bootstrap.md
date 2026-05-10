# Remote Agent Workflow Bootstrap Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build and publish a portable bootstrap kit that lets a fresh macOS Codex agent rediscover, repair, and verify a Mac Codex -> Tailscale -> SSH -> Windows WSL2 -> Hermes/Codex workflow.

**Architecture:** The kit is file-based and script-driven. `MASTER_PROMPT.md` directs a future Codex agent through phase gates, while shell scripts perform discovery, repair, verification, and reporting with machine-readable summaries. Configuration separates examples from discovered identity so the pack works across different Macs, users, Tailscale hosts, Windows accounts, and WSL distro names.

**Tech Stack:** POSIX Bash, macOS shell tools, OpenSSH, Tailscale CLI, Windows OpenSSH, WSL2, Hermes CLI, Python 3 standard library for YAML-safe light parsing where shell is brittle, Git/GitHub CLI for publication.

---

## File Structure

Create these production files:

- `MASTER_PROMPT.md`: agent-facing orchestration prompt and phase contract.
- `README.md`: human-facing overview and quick start.
- `LICENSE`: MIT license unless the user chooses a different license before publication.
- `.gitignore`: excludes logs, snapshots, generated identity, archives, and secret-bearing files.
- `config/identity.schema.yaml`: portable identity schema.
- `config/known-good-hints.yaml`: non-authoritative examples from the current known-good workflow.
- `config/recovery-policy.yaml`: safety, secret, migration, and success policy.
- `scripts/lib/common.sh`: shared logging, timestamp, workspace, command, and key-value helpers.
- `scripts/lib/identity.py`: small YAML reader/writer for `config/identity.yaml` without requiring PyYAML.
- `scripts/00_collect_mac_state.sh`: local Mac baseline discovery.
- `scripts/10_discover_tailscale_targets.sh`: Tailscale host discovery.
- `scripts/20_setup_ssh_workbox.sh`: SSH alias setup and validation.
- `scripts/30_probe_windows_wsl.sh`: Windows OpenSSH and WSL probe.
- `scripts/40_bootstrap_hermes.sh`: remote Hermes discovery/update/config repair.
- `scripts/50_configure_hermes_gateway.sh`: Hermes gateway service and Polkit repair.
- `scripts/60_migrate_codex_skills_to_hermes.sh`: skill migration, collision cleanup, SOUL policy.
- `scripts/90_end_to_end_verify.sh`: full interop verification and final report.
- `templates/ssh_config_block.template`: marker-bounded SSH config block.
- `templates/hermes_soul_skill_routing_policy.md`: global skill routing policy.
- `templates/hermes_handoff_prompt.md`: remote Hermes migration prompt.
- `templates/polkit_hermes_gateway.rules`: Polkit rule template.
- `reports/.gitkeep`, `logs/.gitkeep`, `snapshots/.gitkeep`: tracked directories.

The current design spec remains at:

- `docs/superpowers/specs/2026-05-10-remote-agent-workflow-bootstrap-design.md`

---

### Task 1: Repository Skeleton, Policy Config, and Public Hygiene

**Files:**
- Create: `README.md`
- Create: `LICENSE`
- Create: `.gitignore`
- Create: `config/identity.schema.yaml`
- Create: `config/known-good-hints.yaml`
- Create: `config/recovery-policy.yaml`
- Create: `logs/.gitkeep`
- Create: `reports/.gitkeep`
- Create: `snapshots/.gitkeep`

- [ ] **Step 1: Create directory skeleton**

Run:

```bash
mkdir -p config scripts/lib templates logs reports snapshots
touch logs/.gitkeep reports/.gitkeep snapshots/.gitkeep
```

Expected: directories exist and `find config scripts templates logs reports snapshots -maxdepth 2 -type d` prints all six top-level kit directories.

- [ ] **Step 2: Create `.gitignore`**

Write:

```gitignore
# Runtime outputs
logs/*
!logs/.gitkeep
reports/*
!reports/.gitkeep
snapshots/*
!snapshots/.gitkeep

# Generated identity and transferred bundles
config/identity.yaml
*.tgz
*.tar.gz
*.zip

# Secret-bearing local files
.env
*.pem
*.key
id_ed25519
id_rsa
known_hosts

# macOS/editor noise
.DS_Store
*.swp
```

Expected: generated recovery evidence and secrets are not tracked by default.

- [ ] **Step 3: Create `LICENSE`**

Use MIT text with copyright holder:

```text
MIT License

Copyright (c) 2026 Remote Agent Workflow Bootstrap contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

Expected: public repository can be licensed without adding private identity.

- [ ] **Step 4: Create `config/identity.schema.yaml`**

Write exactly:

```yaml
local_mac:
  username: null
  home: null
  codex_workspace_root: null

tailscale:
  selected_host: null
  selected_ip: null
  selected_dns_name: null

remote_windows:
  username: null
  hostname: null
  ssh_port: 22

remote_wsl:
  distro: null
  linux_user: null
  home: null

hermes:
  cli_path: null
  home: null
  config_path: null
  gateway_unit: null
  gateway_unit_type: null
```

Expected: this file contains no user secrets and no required local identity.

- [ ] **Step 5: Create `config/known-good-hints.yaml`**

Write exactly:

```yaml
portability:
  intended_for:
    - fresh macOS machine with Codex installed
    - different macOS username
    - different Tailscale machine name
    - different Windows username
    - different WSL Ubuntu distro name
  never_assume:
    - macOS username
    - remote Windows username
    - Tailscale hostname
    - SSH key path beyond standard defaults
    - WSL distro name
    - Hermes install path

known_good_examples:
  ssh_alias_plain: workbox-plain
  ssh_alias_wsl: workbox
  tailscale_host_example: example-host.tailnet.example.ts.net
  windows_user_example: example-windows-user
  wsl_distro_example: Ubuntu-24.04
  hermes_home_example: /home/example-user/.hermes
  hermes_cli_example: /home/example-user/.local/bin/hermes
```

Expected: current values are examples only.

- [ ] **Step 6: Create `config/recovery-policy.yaml`**

Write exactly:

```yaml
authority:
  autonomous_reversible_work: true
  ask_for_credentials: true
  ask_for_destructive_actions: true
  ask_for_external_production_writes: true

secrets:
  never_write_to_recovery_workspace:
    - ssh_private_keys
    - tailscale_auth_keys
    - api_tokens
    - discord_tokens
    - hermes_env_values
  allowed_secure_locations:
    - ~/.ssh
    - macOS Keychain
    - Tailscale login/session
    - ~/.hermes/.env
    - Windows Credential Manager

held_items:
  coder_profile: hold

excluded_migrations:
  - portfolio-polisher

success_level:
  required: full_interop
```

Expected: held and excluded items are explicit.

- [ ] **Step 7: Create `README.md`**

Write a concise public README with these sections:

```markdown
# Remote Agent Workflow Bootstrap

Portable bootstrap kit for reconstructing a Mac Codex -> Tailscale -> SSH -> Windows WSL2 -> Hermes/Codex remote agent workflow.

## What This Is

This repository gives a future Codex agent a master prompt, scripts, templates, and verification contracts. It is designed for a fresh macOS machine with Codex installed.

## What This Is Not

It is not a machine image, password vault, device management system, or secret backup.

## Quick Start

1. Open this repository in Codex on macOS.
2. Give Codex `MASTER_PROMPT.md`.
3. Let Codex create or reuse `~/Documents/Codex/recovery-workspace`.
4. Provide credentials only when Codex asks for Tailscale, SSH, sudo, or external publication access.
5. Review `reports/final-recovery-report.md`.

## Safety

Secrets are never written to this repository. Generated identity and logs are ignored by git.

## Scope

The default target workflow is:

```text
Mac Codex -> Tailscale -> SSH -> Windows OpenSSH -> WSL2 Ubuntu -> Hermes/Codex
```

## License

MIT
```

Expected: README is reusable by other users and does not imply the current user's hostnames are required.

- [ ] **Step 8: Verify skeleton and commit**

Run:

```bash
git status --short
git add README.md LICENSE .gitignore config/identity.schema.yaml config/known-good-hints.yaml config/recovery-policy.yaml logs/.gitkeep reports/.gitkeep snapshots/.gitkeep
git commit -m "Create portable bootstrap kit skeleton" -m "Add public repository structure, policy config, and hygiene defaults before implementation scripts.\n\nConstraint: generated identity, logs, archives, and secret-bearing files must stay untracked.\nRejected: embedding private recovery values as required config | portability requires discovery-first identity.\nConfidence: high\nScope-risk: narrow\nDirective: keep known-good values as examples only.\nTested: skeleton files reviewed for secret and path assumptions.\nNot-tested: runtime scripts are not created yet."
```

Expected: commit succeeds and `git status --short` is clean except unrelated existing files already outside the task scope.

---

### Task 2: Shared Script Library and Identity Writer

**Files:**
- Create: `scripts/lib/common.sh`
- Create: `scripts/lib/identity.py`

- [ ] **Step 1: Create `scripts/lib/common.sh`**

Write:

```bash
#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KIT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
LOG_DIR="${KIT_ROOT}/logs"
SNAPSHOT_DIR="${KIT_ROOT}/snapshots"
REPORT_DIR="${KIT_ROOT}/reports"
CONFIG_DIR="${KIT_ROOT}/config"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

mkdir -p "$LOG_DIR" "$SNAPSHOT_DIR" "$REPORT_DIR" "$CONFIG_DIR"

log() {
  printf '[%s] %s\n' "$(date -Iseconds)" "$*"
}

die() {
  log "ERROR: $*"
  printf 'RESULT=FAIL\n'
  exit 1
}

partial() {
  log "PARTIAL: $*"
  printf 'RESULT=PARTIAL\n'
  exit 0
}

pass() {
  log "PASS: $*"
  printf 'RESULT=PASS\n'
  exit 0
}

have() {
  command -v "$1" >/dev/null 2>&1
}

snapshot_command() {
  local name="$1"
  shift
  if [[ ! "$name" =~ ^[A-Za-z0-9._-]+$ ]]; then
    die "invalid snapshot name: $name"
  fi
  local out="${SNAPSHOT_DIR}/${name}-${TIMESTAMP}.txt"
  set +e
  "$@" >"$out" 2>&1
  local status=$?
  set -e
  printf '%s\n' "$out"
  return "$status"
}

kv() {
  local key="$1"
  local value="$2"
  printf '%s=%s\n' "$key" "$value"
}

identity_set() {
  python3 "${SCRIPT_DIR}/identity.py" set "$@"
}

identity_get() {
  python3 "${SCRIPT_DIR}/identity.py" get "$@"
}
```

Expected: helpers centralize logging and identity access.

- [ ] **Step 2: Create `scripts/lib/identity.py`**

Write:

```python
#!/usr/bin/env python3
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
IDENTITY = ROOT / "config" / "identity.yaml"
SCHEMA = ROOT / "config" / "identity.schema.yaml"


def parse_scalar(value):
    if value == "null":
        return None
    if value.startswith('"'):
        return json.loads(value)
    if value.isdigit():
        return int(value)
    return value


def load_simple_yaml(path):
    data = {}
    stack = [(0, data)]
    if not path.exists():
        return data
    for raw in path.read_text().splitlines():
        if not raw.strip() or raw.lstrip().startswith("#"):
            continue
        indent = len(raw) - len(raw.lstrip(" "))
        key, _, value = raw.strip().partition(":")
        value = value.strip()
        while stack and indent < stack[-1][0]:
            stack.pop()
        parent = stack[-1][1]
        if value == "":
            parent[key] = {}
            stack.append((indent + 2, parent[key]))
        else:
            parent[key] = parse_scalar(value)
    return data


def dump_simple_yaml(data, indent=0):
    lines = []
    for key, value in data.items():
        prefix = " " * indent
        if isinstance(value, dict):
            lines.append(f"{prefix}{key}:")
            lines.extend(dump_simple_yaml(value, indent + 2))
        elif value is None:
            lines.append(f"{prefix}{key}: null")
        else:
            if isinstance(value, int):
                lines.append(f"{prefix}{key}: {value}")
            else:
                escaped = str(value).replace("\\n", " ")
                lines.append(f"{prefix}{key}: {json.dumps(escaped)}")
    return lines


def ensure_identity():
    if not IDENTITY.exists():
        IDENTITY.write_text(SCHEMA.read_text())
    return load_simple_yaml(IDENTITY)


def set_path(data, dotted, value):
    cur = data
    parts = dotted.split(".")
    for part in parts[:-1]:
        cur = cur.setdefault(part, {})
    cur[parts[-1]] = value


def schema_leaf(schema, dotted):
    cur = schema
    for part in dotted.split("."):
        if not isinstance(cur, dict) or part not in cur:
            return None, False
        cur = cur[part]
    return cur, not isinstance(cur, dict)


def get_path(data, dotted):
    cur = data
    for part in dotted.split("."):
        if not isinstance(cur, dict) or part not in cur:
            return ""
        cur = cur[part]
    return "" if cur is None else str(cur)


def main():
    if len(sys.argv) < 3 or sys.argv[1] not in {"get", "set", "json"}:
        print("usage: identity.py get path | set path value | json path", file=sys.stderr)
        return 2
    data = ensure_identity()
    cmd = sys.argv[1]
    if cmd == "get":
        print(get_path(data, sys.argv[2]))
        return 0
    if cmd == "json":
        print(json.dumps(data, indent=2, sort_keys=True))
        return 0
    if len(sys.argv) < 4:
        print("set requires value", file=sys.stderr)
        return 2
    schema = load_simple_yaml(SCHEMA)
    leaf, allowed = schema_leaf(schema, sys.argv[2])
    if not allowed:
        print(f"unknown identity path: {sys.argv[2]}", file=sys.stderr)
        return 2
    value = parse_scalar(sys.argv[3])
    if isinstance(leaf, int) and isinstance(value, str):
        if not value.isdigit():
            print(f"identity path expects integer: {sys.argv[2]}", file=sys.stderr)
            return 2
        value = int(value)
    set_path(data, sys.argv[2], value)
    IDENTITY.write_text("\\n".join(dump_simple_yaml(data)) + "\\n")
    print(f"{sys.argv[2]}={sys.argv[3]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
```

Expected: no PyYAML dependency is required for simple nested identity files.

- [ ] **Step 3: Make helpers executable and verify syntax**

Run:

```bash
chmod +x scripts/lib/common.sh scripts/lib/identity.py
bash -n scripts/lib/common.sh
python3 -m py_compile scripts/lib/identity.py
python3 scripts/lib/identity.py set local_mac.username test-user
python3 scripts/lib/identity.py get local_mac.username
rm -f config/identity.yaml
```

Expected: `test-user` is printed, then generated `config/identity.yaml` is removed.

- [ ] **Step 4: Commit shared library**

Run:

```bash
git add scripts/lib/common.sh scripts/lib/identity.py
git commit -m "Add shared recovery script helpers" -m "Centralize logging, snapshots, and identity persistence for the bootstrap scripts.\n\nConstraint: scripts must run on a fresh macOS Codex environment without third-party Python packages.\nRejected: requiring PyYAML | it adds an avoidable dependency for a fixed simple schema.\nConfidence: high\nScope-risk: narrow\nDirective: keep identity.yaml generated and untracked.\nTested: bash syntax, Python bytecode compilation, identity set/get smoke check.\nNot-tested: downstream scripts are not connected yet."
```

Expected: commit succeeds.

---

### Task 3: Mac and Tailscale Discovery Scripts

**Files:**
- Create: `scripts/00_collect_mac_state.sh`
- Create: `scripts/10_discover_tailscale_targets.sh`

- [ ] **Step 1: Create `scripts/00_collect_mac_state.sh`**

Write:

```bash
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
```

Expected: missing tools are reported but not installed.

- [ ] **Step 2: Create `scripts/10_discover_tailscale_targets.sh`**

Write:

```bash
#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

log_file="${LOG_DIR}/10_discover_tailscale_targets-${TIMESTAMP}.log"
exec > >(tee "$log_file") 2>&1

log "Discovering Tailscale targets"

have tailscale || partial "tailscale CLI missing; install or log in to Tailscale before continuing"
have python3 || partial "python3 missing; cannot parse tailscale status JSON"

status_json="${SNAPSHOT_DIR}/tailscale-status-${TIMESTAMP}.json"
status_err="${status_json}.err"
if ! tailscale status --json >"$status_json" 2>"$status_err"; then
  cat "$status_err"
  kv "TAILSCALE_STATUS_JSON" "$status_json"
  kv "TAILSCALE_STATUS_ERR" "$status_err"
  partial "tailscale status failed; user action required for Tailscale login or daemon"
fi

if ! candidate_output="$(python3 - "$status_json" <<'PY'
import json
import sys
from pathlib import Path


def peer_record(peer):
    dns = peer.get("DNSName", "").rstrip(".")
    host = peer.get("HostName", "")
    ips = peer.get("TailscaleIPs", [])
    os_name = peer.get("OS", "")
    return {
        "dns": dns,
        "host": host,
        "ip": ips[0] if ips else "",
        "os": os_name,
        "selected_host": dns or (ips[0] if ips else host),
    }


def is_windows_like(peer):
    os_name = peer.get("OS", "").lower()
    host = peer.get("HostName", "").lower()
    dns = peer.get("DNSName", "").lower()
    return (
        os_name.startswith("windows")
        or "windows" in host
        or host.startswith("win")
        or "pc" in host
        or "windows" in dns
    )


status = json.loads(Path(sys.argv[1]).read_text())
online_peers = [
    peer for peer in status.get("Peer", {}).values() if peer.get("Online", False)
]
windows_like = [peer for peer in online_peers if is_windows_like(peer)]
chosen_peers = windows_like or online_peers
candidates = [peer_record(peer) for peer in chosen_peers]

for idx, candidate in enumerate(candidates, 1):
    print(f"CANDIDATE_{idx}_DNS={candidate['dns']}")
    print(f"CANDIDATE_{idx}_HOST={candidate['host']}")
    print(f"CANDIDATE_{idx}_IP={candidate['ip']}")
    print(f"CANDIDATE_{idx}_OS={candidate['os']}")

if candidates:
    chosen = candidates[0]
    print(f"SELECTED_DNS={chosen['dns']}")
    print(f"SELECTED_HOST={chosen['selected_host']}")
    print(f"SELECTED_IP={chosen['ip']}")
else:
    print("NO_CANDIDATES=1")
PY
)"; then
  kv "TAILSCALE_STATUS_JSON" "$status_json"
  partial "Unable to parse tailscale status JSON"
fi

printf '%s\n' "$candidate_output"

selected_dns="$(printf '%s\n' "$candidate_output" | awk -F= '$1 == "SELECTED_DNS" {print substr($0, index($0, "=") + 1); exit}')"
selected_host="$(printf '%s\n' "$candidate_output" | awk -F= '$1 == "SELECTED_HOST" {print substr($0, index($0, "=") + 1); exit}')"
selected_ip="$(printf '%s\n' "$candidate_output" | awk -F= '$1 == "SELECTED_IP" {print substr($0, index($0, "=") + 1); exit}')"

if [ -z "$selected_host" ]; then
  kv "TAILSCALE_STATUS_JSON" "$status_json"
  partial "No online Tailscale target candidates found"
fi

identity_set tailscale.selected_host "$selected_host"
identity_set tailscale.selected_dns_name "$selected_dns"
identity_set tailscale.selected_ip "$selected_ip"

kv "SELECTED_DNS" "$selected_dns"
kv "SELECTED_HOST" "$selected_host"
kv "SELECTED_IP" "$selected_ip"
kv "TAILSCALE_STATUS_JSON" "$status_json"
kv "LOG_FILE" "$log_file"
pass "Tailscale target discovered"
```

Expected: online Windows-like host is preferred, with fallback to first online peer.

- [ ] **Step 3: Verify script syntax**

Run:

```bash
chmod +x scripts/00_collect_mac_state.sh scripts/10_discover_tailscale_targets.sh
bash -n scripts/00_collect_mac_state.sh
bash -n scripts/10_discover_tailscale_targets.sh
```

Expected: no syntax errors.

- [ ] **Step 4: Run safe local baseline**

Run:

```bash
scripts/00_collect_mac_state.sh
```

Expected: output ends with `RESULT=PASS` or `RESULT=PARTIAL` and writes a log file under `logs/`.

- [ ] **Step 5: Commit Mac and Tailscale discovery scripts**

Run:

```bash
git add scripts/00_collect_mac_state.sh scripts/10_discover_tailscale_targets.sh
git commit -m "Add Mac and Tailscale discovery scripts" -m "Discover local prerequisites and remote Tailscale candidates before any SSH or WSL repair.\n\nConstraint: discovery must not install tools or assume the current user's hostnames.\nRejected: hardcoding the known-good Tailscale host | other users need automatic target discovery.\nConfidence: high\nScope-risk: narrow\nDirective: treat Tailscale login failures as user-action-required, not script failures.\nTested: shell syntax and local baseline run.\nNot-tested: Tailscale discovery may require an authenticated Tailscale session."
```

Expected: commit succeeds.

---

### Task 4: SSH Alias and Windows WSL Probe

**Files:**
- Create: `templates/ssh_config_block.template`
- Create: `scripts/20_setup_ssh_workbox.sh`
- Create: `scripts/30_probe_windows_wsl.sh`

- [ ] **Step 1: Create `templates/ssh_config_block.template`**

Write:

```sshconfig
# BEGIN CODEX-HERMES-REMOTE-WORKFLOW
Host {{SSH_ALIAS_PLAIN}}
  HostName {{TAILSCALE_HOST}}
  User {{WINDOWS_USER}}
  Port {{SSH_PORT}}
  IdentityFile {{IDENTITY_FILE}}
  IdentitiesOnly yes

Host {{SSH_ALIAS_WSL}}
  HostName {{TAILSCALE_HOST}}
  User {{WINDOWS_USER}}
  Port {{SSH_PORT}}
  IdentityFile {{IDENTITY_FILE}}
  IdentitiesOnly yes
{{WSL_REMOTE_COMMAND_BLOCK}}
# END CODEX-HERMES-REMOTE-WORKFLOW
```

Expected: template has markers, no private values, and defers WSL command rendering through `{{WSL_REMOTE_COMMAND_BLOCK}}`.

- [ ] **Step 2: Create `scripts/20_setup_ssh_workbox.sh`**

Write a script that:

```bash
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
```

Expected: script writes marker-bounded SSH config, asks for `WINDOWS_USER` only when not discovered, and requires `CREATE_SSH_KEY=1` before creating a missing SSH key. If `remote_wsl.distro` is not known yet, the WSL alias is written without a guessed `RemoteCommand`; after `scripts/30_probe_windows_wsl.sh` discovers the distro, rerun this script to install the concrete WSL command. `DRY_RUN=1` renders the marker-bounded block without creating keys or editing `~/.ssh/config`.

- [ ] **Step 3: Create `scripts/30_probe_windows_wsl.sh`**

Write a script that:

```bash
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
escaped_bash = bash_script.replace("'", "''")
powershell = (
    f"$Distro = '{escaped_distro}'; "
    f"$Script = '{escaped_bash}'; "
    "& wsl.exe -d $Distro --cd '~' -e bash -lc $Script"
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
```

Expected: script selects an Ubuntu-like distro but can fall back to another listed distro.

- [ ] **Step 4: Verify syntax**

Run:

```bash
chmod +x scripts/20_setup_ssh_workbox.sh scripts/30_probe_windows_wsl.sh
bash -n scripts/20_setup_ssh_workbox.sh
bash -n scripts/30_probe_windows_wsl.sh
```

Expected: no syntax errors.

- [ ] **Step 5: Commit SSH and WSL scripts**

Run:

```bash
git add templates/ssh_config_block.template scripts/20_setup_ssh_workbox.sh scripts/30_probe_windows_wsl.sh
git commit -m "Add SSH and WSL recovery probes" -m "Configure marker-bounded SSH aliases and verify Windows OpenSSH plus WSL access.\n\nConstraint: aliases must be generated from discovered identity, not hardcoded to one user's host.\nRejected: editing all of ~/.ssh/config by rewrite | marker-bounded updates are safer and reversible.\nConfidence: medium\nScope-risk: moderate\nDirective: authentication failures should stop as user-action-required, not trigger destructive SSH changes.\nTested: shell syntax checks.\nNot-tested: live remote SSH depends on user credentials and Tailscale reachability."
```

Expected: commit succeeds.

---

### Task 5: Hermes Bootstrap and Gateway Repair

**Files:**
- Create: `templates/polkit_hermes_gateway.rules`
- Create: `scripts/40_bootstrap_hermes.sh`
- Create: `scripts/50_configure_hermes_gateway.sh`

- [x] **Step 1: Create `templates/polkit_hermes_gateway.rules`**

Write:

```javascript
polkit.addRule(function(action, subject) {
  if (
    action.id == "org.freedesktop.systemd1.manage-units" &&
    subject.user == "{{WSL_USER}}"
  ) {
    var unit = action.lookup("unit");
    var verb = action.lookup("verb");

    if (
      unit == "{{GATEWAY_UNIT}}" &&
      ["start", "stop", "restart", "reload", "try-restart"].indexOf(verb) >= 0
    ) {
      return polkit.Result.YES;
    }
  }
});
```

Expected: rule is limited to one user and one unit.

- [x] **Step 2: Create `scripts/40_bootstrap_hermes.sh`**

Write a script that:

```bash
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
script = sys.argv[2].replace("'", "''")
powershell = (
    f"$Distro = '{distro}'; "
    f"$Script = '{script}'; "
    "& wsl.exe -d $Distro --cd '~' -e bash -lc $Script"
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
```

Expected: existing Hermes is updated/configured; missing Hermes is clearly reported as user-action-required.

- [x] **Step 3: Create `scripts/50_configure_hermes_gateway.sh`**

Write a script that:

```bash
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
script = sys.argv[2].replace("'", "''")
powershell = (
    f"$Distro = '{distro}'; "
    f"$Script = '{script}'; "
    "& wsl.exe -d $Distro --cd '~' -e bash -lc $Script"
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
```

Expected: system unit receives a constrained Polkit rule; user unit uses `systemctl --user`.

- [x] **Step 4: Verify syntax**

Run:

```bash
chmod +x scripts/40_bootstrap_hermes.sh scripts/50_configure_hermes_gateway.sh
bash -n scripts/40_bootstrap_hermes.sh
bash -n scripts/50_configure_hermes_gateway.sh
```

Expected: no syntax errors.

- [x] **Step 5: Commit Hermes bootstrap and gateway scripts**

Run:

```bash
git add templates/polkit_hermes_gateway.rules scripts/40_bootstrap_hermes.sh scripts/50_configure_hermes_gateway.sh
git commit -m "Add Hermes bootstrap and gateway repair" -m "Repair Hermes config and gateway restart permissions through discovered WSL identity.\n\nConstraint: gateway privilege must be limited to one user and one Hermes unit.\nRejected: broad passwordless sudo for systemctl | it grants more authority than the workflow needs.\nConfidence: medium\nScope-risk: moderate\nDirective: do not store sudo passwords or Hermes secrets in the recovery workspace.\nTested: shell syntax checks.\nNot-tested: live Polkit application requires remote sudo authority."
```

Expected: commit succeeds.

Task 5 implementation hardening:

- Remote WSL execution uses encoded PowerShell wrappers instead of interpolating raw WSL distro names into SSH command strings.
- `scripts/50_configure_hermes_gateway.sh` supports `DRY_RUN=1` with explicit `WSL_DISTRO`, `WSL_USER`, `HERMES_GATEWAY_UNIT`, and `HERMES_GATEWAY_UNIT_TYPE` overrides so Polkit rendering can be verified without remote service writes.
- System gateway repair installs only the constrained Polkit rule after `sudo -n true` succeeds; unavailable sudo authority returns `USER_ACTION_REQUIRED`/`RESULT=PARTIAL`.
- No broad sudoers rule is created, and the Polkit template remains limited to the discovered WSL user, the selected gateway unit, and start/stop/restart/reload/try-restart verbs.

---

### Task 6: Hermes Skill Migration Templates and Script

**Files:**
- Create: `templates/hermes_soul_skill_routing_policy.md`
- Create: `templates/hermes_handoff_prompt.md`
- Create: `scripts/60_migrate_codex_skills_to_hermes.sh`

- [ ] **Step 1: Create `templates/hermes_soul_skill_routing_policy.md`**

Write:

```markdown
<!-- BEGIN HERMES SKILL ROUTING POLICY (migrated from Codex) -->

## Skill Routing Policy

Before replying or acting on any nontrivial task, inspect the available skills index. If the task clearly matches an installed skill, load the narrowest applicable skill with `skill_view(name)` and follow it before using a raw terminal-only or ad hoc path.

Treat explicit slash-invoked skills as deterministic. Treat natural-language requests that clearly match a skill description as strong routing signals unless a higher-priority safety, credential, destructive-action, or authority boundary blocks use.

Classify each nontrivial task before acting:
1. Explicit command or skill invocation.
2. Safety and authority boundary: destructive, credentialed, external write, production, or materially branching.
3. Surface: local repo/code, browser/UI, macOS/iOS app, web app, GitHub, Google Drive, Notion, Office artifact, automation, or mixed.
4. Process need: ambiguity/design, bug/root cause, behavior change/TDD, implementation plan, parallel work, review, or final verification.
5. Required proof: test, build, connector readback, browser check, simulator check, artifact render, automation readback, or external API result.

Compose skills deliberately for mixed work: use a process skill first, then a domain skill. Examples: systematic debugging before framework-specific fixes, TDD before behavior-changing implementation, verification before claiming completion.

Do not load unrelated skills just because they exist. If no skill is relevant, proceed normally and verify the work with the lightest sufficient proof.

<!-- END HERMES SKILL ROUTING POLICY (migrated from Codex) -->
```

Expected: policy is marker-bounded and independent of Codex-only tools.

- [ ] **Step 2: Create `templates/hermes_handoff_prompt.md`**

Write a remote Hermes prompt that includes:

```markdown
# Hermes Skill Migration Handoff

You are migrating selected Codex skills into Hermes.

Rules:
- Preserve existing Hermes skills when names collide.
- If a Codex skill duplicates an existing Hermes skill, add only missing reinforcement guidance to the existing Hermes skill.
- Remove duplicate migrated residue after collision resolution.
- Do not migrate `portfolio-polisher`.
- Do not migrate Codex App-only tools, connector-only skills, browser/computer-use plugin skills, or artifact-runtime skills unless explicitly requested.
- Apply `templates/hermes_soul_skill_routing_policy.md` to `~/.hermes/SOUL.md` as global context, not as a normal skill.
- Verify with `hermes skills list`, a portfolio-polisher absence check, duplicate-name check, and a harmless `hermes chat` smoke test when available.

Report:
- copied skills
- adapted skills
- collisions resolved
- skipped skills
- exact changed files
- exact verification commands
- residual risks
```

Expected: prompt captures migration policy without private local paths.

- [ ] **Step 3: Create `scripts/60_migrate_codex_skills_to_hermes.sh`**

Write a script that packages available local source material, sends templates, and runs a remote migration helper:

```bash
#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

log_file="${LOG_DIR}/60_migrate_codex_skills_to_hermes-${TIMESTAMP}.log"
exec > >(tee "$log_file") 2>&1

alias_plain="${SSH_ALIAS_PLAIN:-workbox-plain}"
distro="$(identity_get remote_wsl.distro)"
[ -n "$distro" ] || partial "No WSL distro in identity"

remote() {
  ssh "$alias_plain" "wsl.exe -d ${distro} --cd ~ -e bash -lc '$*'"
}

bundle="${SNAPSHOT_DIR}/codex-hermes-skill-migration-${TIMESTAMP}.tgz"
tar -czf "$bundle" templates/hermes_soul_skill_routing_policy.md templates/hermes_handoff_prompt.md docs/hermes-attach-shortlist.md docs/hermes-skill-migration-brief.md sources 2>/dev/null || \
  tar -czf "$bundle" templates/hermes_soul_skill_routing_policy.md templates/hermes_handoff_prompt.md

scp "$bundle" "${alias_plain}:C:/Users/Public/codex-hermes-skill-migration.tgz" >/dev/null

remote "mkdir -p ~/codex-hermes-skill-migration && tar -xzf /mnt/c/Users/Public/codex-hermes-skill-migration.tgz -C ~/codex-hermes-skill-migration"

remote "python3 - <<'PY'
from pathlib import Path
import shutil

home = Path.home()
root = home / 'codex-hermes-skill-migration'
skills_root = home / '.hermes' / 'skills'
skills_root.mkdir(parents=True, exist_ok=True)

policy = (root / 'templates' / 'hermes_soul_skill_routing_policy.md').read_text()
soul = home / '.hermes' / 'SOUL.md'
text = soul.read_text() if soul.exists() else '# Hermes Agent Persona\\n'
start = '<!-- BEGIN HERMES SKILL ROUTING POLICY (migrated from Codex) -->'
end = '<!-- END HERMES SKILL ROUTING POLICY (migrated from Codex) -->'
if start in text and end in text:
    before = text.split(start)[0].rstrip()
    after = text.split(end, 1)[1].lstrip()
    text = before + '\\n\\n' + policy.strip() + '\\n\\n' + after
else:
    text = text.rstrip() + '\\n\\n' + policy.strip() + '\\n'
soul.write_text(text)

for path in skills_root.rglob('*portfolio-polisher*'):
    if path.is_dir():
        shutil.rmtree(path)
    elif path.exists():
        path.unlink()

print('SOUL_POLICY=PASS')
print('PORTFOLIO_POLISHER=EXCLUDED')
PY"

skills_out="${SNAPSHOT_DIR}/hermes-skills-list-${TIMESTAMP}.txt"
remote "hermes skills list" >"$skills_out" 2>&1 || partial "hermes skills list failed after migration policy"
cat "$skills_out"

if remote "grep -RIl 'portfolio-polisher' ~/.hermes/skills ~/.hermes/SOUL.md 2>/dev/null"; then
  partial "portfolio-polisher reference found after exclusion"
fi

if remote "grep -q 'HERMES SKILL ROUTING POLICY' ~/.hermes/SOUL.md"; then
  kv "SOUL_POLICY" "PASS"
else
  partial "SOUL policy missing"
fi

kv "PORTFOLIO_POLISHER" "EXCLUDED"
kv "LOG_FILE" "$log_file"
pass "Hermes skill migration policy applied"
```

Expected: this first implementation guarantees SOUL policy and exclusion; later enhancements may add deeper skill-copy logic from `sources/`.

Hardening applied in the implementation:
- Build a manifest from required templates plus optional docs/source material that actually exists.
- Treat `docs/hermes-attach-shortlist.md`, `docs/hermes-skill-migration-brief.md`, and `sources/` as optional inputs.
- Include only intended non-secret source file types from `sources/`; exclude hidden files, keys, env files, and archive outputs.
- Use the encoded PowerShell WSL invocation pattern with `SSH_ALIAS_PLAIN` and `remote_wsl.distro` validation.
- Make `DRY_RUN=1` local-only: print bundle manifest and planned remote actions without SSH writes.
- Limit portfolio-polisher removal to paths under `~/.hermes/skills`.
- Verify both SOUL policy markers and portfolio-polisher exclusion after the remote apply.
- Skip optional docs/source files from the transfer bundle when they contain private local path markers.
- Bound optional `hermes chat` smoke with `timeout` and require the expected smoke token.

- [ ] **Step 4: Verify syntax**

Run:

```bash
chmod +x scripts/60_migrate_codex_skills_to_hermes.sh
bash -n scripts/60_migrate_codex_skills_to_hermes.sh
```

Expected: no syntax errors.

- [ ] **Step 5: Commit skill migration script**

Run:

```bash
git add templates/hermes_soul_skill_routing_policy.md templates/hermes_handoff_prompt.md scripts/60_migrate_codex_skills_to_hermes.sh
git commit -m "Add Hermes skill migration policy flow" -m "Apply the global skill routing policy and enforce excluded migration scope for Hermes.\n\nConstraint: existing Hermes skills win on collision and portfolio-polisher stays excluded.\nRejected: blindly copying every Codex skill | many skills depend on Codex-only runtimes or connectors.\nConfidence: medium\nScope-risk: moderate\nDirective: expand copying only after smoke tests prove portability.\nTested: shell syntax check.\nNot-tested: live remote migration requires SSH and Hermes access."
```

Expected: commit succeeds.

---

### Task 7: End-to-End Verification, Report Generation, and Master Prompt

**Files:**
- Create: `scripts/90_end_to_end_verify.sh`
- Create: `MASTER_PROMPT.md`

- [ ] **Step 1: Create `scripts/90_end_to_end_verify.sh`**

Write:

```bash
#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

log_file="${LOG_DIR}/90_end_to_end_verify-${TIMESTAMP}.log"
report_file="${REPORT_DIR}/final-recovery-report.md"
exec > >(tee "$log_file") 2>&1

alias_plain="${SSH_ALIAS_PLAIN:-workbox-plain}"
distro="$(identity_get remote_wsl.distro)"
[ -n "$distro" ] || partial "No WSL distro in identity"

remote() {
  ssh "$alias_plain" "wsl.exe -d ${distro} --cd ~ -e bash -lc '$*'"
}

summary="PASS"
optional_missing=()
user_required=()

ssh "$alias_plain" "echo WINDOWS_SSH_OK" | grep -q WINDOWS_SSH_OK || summary="BLOCKED"
remote "echo WSL_OK" | grep -q WSL_OK || summary="BLOCKED"
remote "hermes --version" | tee "${SNAPSHOT_DIR}/verify-hermes-version-${TIMESTAMP}.txt" || summary="BLOCKED"
remote "hermes config check" | tee "${SNAPSHOT_DIR}/verify-hermes-config-${TIMESTAMP}.txt" || summary="BLOCKED"
remote "hermes skills list" | tee "${SNAPSHOT_DIR}/verify-hermes-skills-${TIMESTAMP}.txt" || summary="BLOCKED"

if remote "systemctl is-active hermes-gateway.service" | grep -q active; then
  gateway_status="active"
else
  gateway_status="not-active"
  summary="PARTIAL"
fi

if remote "command -v codex >/dev/null 2>&1"; then
  remote "codex --version" | tee "${SNAPSHOT_DIR}/verify-codex-version-${TIMESTAMP}.txt" || summary="PARTIAL"
else
  optional_missing+=("remote Codex CLI")
fi

if remote "hermes chat --toolsets skills -q 'Reply exactly: HERMES_SMOKE_OK' 2>/tmp/hermes-smoke.err" | tee "${SNAPSHOT_DIR}/verify-hermes-chat-${TIMESTAMP}.txt" | grep -q HERMES_SMOKE_OK; then
  hermes_chat="PASS"
else
  hermes_chat="PARTIAL"
  summary="PARTIAL"
fi

identity_json="$(python3 "${KIT_ROOT}/scripts/lib/identity.py" json all)"

cat >"$report_file" <<EOF
# Remote Agent Workflow Recovery Report

## Summary
${summary}

## Discovered Identity

\`\`\`json
${identity_json}
\`\`\`

## Restored Workflow

Mac Codex -> Tailscale -> SSH -> Windows -> WSL2 -> Hermes/Codex

## Verification Evidence

- SSH alias: ${alias_plain}
- WSL distro: ${distro}
- Hermes config check: snapshots/verify-hermes-config-${TIMESTAMP}.txt
- Hermes skills list: snapshots/verify-hermes-skills-${TIMESTAMP}.txt
- Hermes chat smoke: ${hermes_chat}
- Gateway service: ${gateway_status}
- Full log: logs/90_end_to_end_verify-${TIMESTAMP}.log

## Changes Made

- Local Mac: SSH config may contain a marker-bounded workflow block.
- Remote Windows: no persistent changes except transferred temporary public files.
- Remote WSL: Hermes config, SOUL policy, and gateway Polkit rule may be updated.
- Hermes: update backup and checkpoint pruning settings are enabled.

## Secrets Handling

No secret values were written to the recovery workspace.

## Optional Missing

$(printf -- '- %s\n' "${optional_missing[@]:-none}")

## User Action Required

$(printf -- '- %s\n' "${user_required[@]:-none}")

## Residual Risk

- Hermes chat smoke can depend on available model credentials and network state.
- Gateway service shape may differ on non-systemd WSL distributions.
EOF

kv "END_TO_END" "$summary"
kv "REPORT_FILE" "$report_file"
kv "LOG_FILE" "$log_file"
if [ "$summary" = "PASS" ]; then
  pass "End-to-end verification passed"
fi
partial "End-to-end verification finished with non-blocking gaps"
```

Expected: final report always records identity, evidence, and residual risks.

Hardening applied in the implementation:
- Keep report summaries in the public contract shape: `PASS`, `PARTIAL`, or `BLOCKED`; stdout still emits `RESULT=FAIL` for blocked verifier exits.
- Run remote WSL probes through non-interactive SSH options and a bounded remote `timeout` wrapper when available.
- Downgrade missing optional remote Codex or Hermes chat smoke evidence to `PARTIAL`, not `PASS`.
- Write the final report on unexpected errors and interrupt signals when possible.
- Require explicit final approval before a future agent creates or pushes a public GitHub repository.

- [ ] **Step 2: Create `MASTER_PROMPT.md`**

Write a master prompt with these exact top-level sections:

```markdown
# Remote Agent Workflow Bootstrap Master Prompt

## Mission

You are Codex running on macOS. Reconstruct and verify a portable remote agent workflow:

Mac Codex -> Tailscale -> SSH -> Windows OpenSSH -> WSL2 Ubuntu -> Hermes/Codex.

## Authority

Proceed autonomously on safe, reversible discovery, local file creation, SSH probing, WSL probing, Hermes configuration, and verification. Ask only for credentials, login, sudo/password prompts, destructive actions, or external publication ambiguity.

## Non-Negotiable Safety Rules

- Do not write secrets to this repository or recovery workspace.
- Do not assume usernames, hostnames, distro names, or install paths.
- Treat `config/known-good-hints.yaml` as examples only.
- Generate `config/identity.yaml` from actual discovery.
- Use scripts before ad hoc command sequences when scripts exist.
- Verify every success claim with command output.

## Execution Phases

1. Run `scripts/00_collect_mac_state.sh`.
2. Run `scripts/10_discover_tailscale_targets.sh`.
3. If Windows username is unknown, ask the user for it, then run `WINDOWS_USER=<value> scripts/20_setup_ssh_workbox.sh`.
4. Run `scripts/30_probe_windows_wsl.sh`.
5. Run `scripts/40_bootstrap_hermes.sh`.
6. Run `scripts/50_configure_hermes_gateway.sh`.
7. Run `scripts/60_migrate_codex_skills_to_hermes.sh`.
8. Run `scripts/90_end_to_end_verify.sh`.
9. Review `reports/final-recovery-report.md`.
10. Prepare public GitHub publication only after secret scan and user-facing evidence.

## Failure Classification

- PASS: verified.
- REPAIRED: issue found, fixed, and verified.
- USER-ACTION-REQUIRED: blocked by auth, credentials, sudo, or external UI.
- OPTIONAL-MISSING: optional component is absent.
- BLOCKED: no safe recovery path remains.

## Publication Rule

The user requested open-source GitHub publication after the kit is complete. Before publishing, run a secret scan, show staged files, confirm repository name if absent, then create/push the public repository.
```

Expected: future Codex can use this as the single top-level instruction.

- [ ] **Step 3: Verify syntax and report generation**

Run:

```bash
chmod +x scripts/90_end_to_end_verify.sh
bash -n scripts/90_end_to_end_verify.sh
rg -n "Mission|Authority|Execution Phases|Publication Rule" MASTER_PROMPT.md
```

Expected: no shell syntax error, and all master prompt headings are found.

- [ ] **Step 4: Commit verification and master prompt**

Run:

```bash
git add scripts/90_end_to_end_verify.sh MASTER_PROMPT.md
git commit -m "Add end-to-end verification and master prompt" -m "Define the executable recovery contract and final report generator for future Codex runs.\n\nConstraint: completion must be evidence-based and portable across identities.\nRejected: prose-only handoff | scripts provide more reproducible proof boundaries.\nConfidence: medium\nScope-risk: moderate\nDirective: do not publish until secret scanning and local validation pass.\nTested: shell syntax and master prompt heading checks.\nNot-tested: live end-to-end recovery depends on remote access."
```

Expected: commit succeeds.

---

### Task 8: Local Validation and Secret Hygiene

**Files:**
- Modify: `README.md`
- Modify: `.gitignore` if validation finds missing generated outputs

- [ ] **Step 1: Run syntax checks for all scripts**

Run:

```bash
for f in scripts/*.sh scripts/lib/*.sh; do bash -n "$f"; done
python3 -m py_compile scripts/lib/identity.py
```

Expected: no output and exit code 0.

- [ ] **Step 2: Run local safe script**

Run:

```bash
scripts/00_collect_mac_state.sh
```

Expected: output ends with `RESULT=PASS` or `RESULT=PARTIAL`; generated `logs/`, `snapshots/`, and `config/identity.yaml` remain untracked because of `.gitignore`.

- [ ] **Step 3: Run secret scan fallback**

Run:

```bash
git ls-files -z | xargs -0 rg -n --hidden --no-ignore-vcs "(-----BEGIN[ -](OPENSSH|RSA)[ -]PRIVATE[ -]KEY-----|TAILSCALE_AUTH[[:space:]]*[:=][[:space:]]*['\\\"]?[A-Za-z0-9_./+=-]{16,}|DISCORD_BOT_TOKEN[[:space:]]*[:=][[:space:]]*['\\\"]?[A-Za-z0-9_./+=-]{16,}|OPENAI_API_KEY[[:space:]]*[:=][[:space:]]*['\\\"]?sk-[A-Za-z0-9_-]{20,}|ANTHROPIC_API_KEY[[:space:]]*[:=][[:space:]]*['\\\"]?[A-Za-z0-9_-]{20,})" || true
```

Expected: no secret-bearing tracked file matches. Known-good examples are allowed only if they are not secrets.

- [ ] **Step 4: Verify no generated identity is tracked**

Run:

```bash
git status --short
git ls-files config/identity.yaml logs reports snapshots
```

Expected: `config/identity.yaml` is not listed; only `.gitkeep` files are tracked under logs/reports/snapshots.

- [ ] **Step 5: Update README with validation evidence**

Add a `Validation` section:

```markdown
## Validation

Before publishing, run:

```bash
for f in scripts/*.sh scripts/lib/*.sh; do bash -n "$f"; done
python3 -m py_compile scripts/lib/identity.py
scripts/00_collect_mac_state.sh
git ls-files -z | xargs -0 rg -n --hidden --no-ignore-vcs "(-----BEGIN[ -](OPENSSH|RSA)[ -]PRIVATE[ -]KEY-----|TAILSCALE_AUTH[[:space:]]*[:=][[:space:]]*['\\\"]?[A-Za-z0-9_./+=-]{16,}|DISCORD_BOT_TOKEN[[:space:]]*[:=][[:space:]]*['\\\"]?[A-Za-z0-9_./+=-]{16,}|OPENAI_API_KEY[[:space:]]*[:=][[:space:]]*['\\\"]?sk-[A-Za-z0-9_-]{20,}|ANTHROPIC_API_KEY[[:space:]]*[:=][[:space:]]*['\\\"]?[A-Za-z0-9_-]{20,})" || true
```
```

Expected: README tells public users how to check the repository.

- [ ] **Step 6: Commit validation updates**

Run:

```bash
git add README.md .gitignore
git commit -m "Document validation and secret hygiene" -m "Make the public release checks explicit before GitHub publication.\n\nConstraint: the repository must be safe to publish without generated identity or secret-bearing logs.\nRejected: relying on manual inspection only | repeatable checks are required before push.\nConfidence: high\nScope-risk: narrow\nDirective: run the secret scan before every public push.\nTested: script syntax, identity ignore behavior, and fallback secret regex scan.\nNot-tested: third-party secret scanners may catch additional patterns."
```

Expected: commit succeeds.

---

### Task 9: Live Remote Smoke Test Against Current Environment

**Files:**
- Generated only: `config/identity.yaml`, `logs/*`, `snapshots/*`, `reports/final-recovery-report.md`

- [ ] **Step 1: Run local discovery**

Run:

```bash
scripts/00_collect_mac_state.sh
scripts/10_discover_tailscale_targets.sh
```

Expected: `config/identity.yaml` contains local Mac and Tailscale data. If Tailscale is not authenticated, classify as `USER-ACTION-REQUIRED`.

- [ ] **Step 2: Run SSH setup with discovered or supplied Windows user**

If `remote_windows.username` is empty, ask the user for the Windows SSH username, then run with that supplied value:

```bash
WINDOWS_USER=<user-provided-windows-ssh-username> scripts/20_setup_ssh_workbox.sh
```

Expected: `SSH_ALIAS_WORKBOX_PLAIN=PASS` or a clear auth-related partial result.

- [ ] **Step 3: Probe WSL and Hermes**

Run:

```bash
scripts/30_probe_windows_wsl.sh
scripts/40_bootstrap_hermes.sh
scripts/50_configure_hermes_gateway.sh
scripts/60_migrate_codex_skills_to_hermes.sh
```

Expected: WSL distro and Hermes paths are discovered; Hermes config check passes; gateway is active or a user action is reported.

Live hardening applied:
- Remote WSL command transport now base64-encodes the Bash payload and decodes it inside WSL before execution. This avoids PowerShell/native-argument corruption of Bash `$()` and quote-heavy scripts.
- The same transport hardening was applied to the WSL probe, Hermes bootstrap, gateway configuration, skill migration, and end-to-end verifier scripts.
- The end-to-end verifier normalizes Windows CRLF probe output before token checks and treats Hermes chat smoke as passing only when the requested token appears in both the echoed query and the model response.
- Skill migration bundles disable macOS AppleDouble/xattr metadata during tar creation to avoid noisy Linux extraction warnings.

- [ ] **Step 4: Run final verification**

Run:

```bash
scripts/90_end_to_end_verify.sh
sed -n '1,220p' reports/final-recovery-report.md
```

Expected: report summary is `PASS` or `PARTIAL` with exact residual risks.

- [ ] **Step 5: Keep generated outputs untracked**

Run:

```bash
git status --short
```

Expected: generated logs, snapshots, reports, and `config/identity.yaml` are not staged. If `reports/final-recovery-report.md` should be included as sample documentation, copy a redacted version to `docs/examples/final-recovery-report.sample.md` in a separate commit.

---

### Task 10: Public GitHub Publication

**Files:**
- Modify: `README.md` only if the repository URL is known before publication.

- [ ] **Step 1: Final tracked-file review**

Run:

```bash
git status --short
git log --oneline --decorate -5
git ls-files
```

Expected: only intended source files are tracked; no generated identity or logs.

- [ ] **Step 2: Final secret scan**

Run:

```bash
git ls-files -z | xargs -0 rg -n --hidden --no-ignore-vcs "(-----BEGIN[ -](OPENSSH|RSA)[ -]PRIVATE[ -]KEY-----|TAILSCALE_AUTH[[:space:]]*[:=][[:space:]]*['\\\"]?[A-Za-z0-9_./+=-]{16,}|DISCORD_BOT_TOKEN[[:space:]]*[:=][[:space:]]*['\\\"]?[A-Za-z0-9_./+=-]{16,}|OPENAI_API_KEY[[:space:]]*[:=][[:space:]]*['\\\"]?sk-[A-Za-z0-9_-]{20,}|ANTHROPIC_API_KEY[[:space:]]*[:=][[:space:]]*['\\\"]?[A-Za-z0-9_-]{20,}|ghp_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]+)" || true
```

Expected: no secret-bearing tracked file matches.

- [ ] **Step 3: Create public GitHub repository**

Use GitHub CLI if authenticated:

```bash
gh auth status
gh repo create remote-agent-workflow-bootstrap --public --source=. --remote=origin --push
```

Expected: repository is created and branch is pushed. If `gh auth status` fails, classify as `USER-ACTION-REQUIRED` and ask the user to authenticate GitHub CLI.

- [ ] **Step 4: Verify remote repository**

Run:

```bash
git remote -v
gh repo view --web --json nameWithOwner,visibility,url
```

Expected: visibility is `PUBLIC`; URL is reported to the user.

- [ ] **Step 5: Final publication report**

Report:

```text
Repository: <GitHub URL>
Visibility: PUBLIC
Latest commit: <hash>
Validation run:
- shell syntax: PASS
- Python compile: PASS
- secret scan: PASS
- live remote smoke: PASS/PARTIAL with report path
```

Expected: user has a concise, evidence-backed publication closeout.

---

## Self-Review Checklist

- Spec coverage: Tasks cover master prompt, config, scripts, templates, logs, reports, portability, secret hygiene, live verification, and GitHub publication.
- Placeholder scan: This plan avoids placeholder instructions and gives exact file paths, script bodies, commands, and expected outputs.
- Type consistency: `identity.yaml` keys match `identity.schema.yaml` and script references.
- Scope check: The plan is a single implementation stream because each task contributes to one bootstrap kit; publication is the final phase, not a separate product.
