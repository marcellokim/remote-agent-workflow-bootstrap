#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

log_file="${LOG_DIR}/60_migrate_codex_skills_to_hermes-${TIMESTAMP}.log"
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
  [[ "$value" =~ ^[A-Za-z0-9._-]+$ ]] || die "${label} contains characters unsafe for ssh invocation"
}

require_distro_name() {
  local value="$1"
  require_single_line "remote_wsl.distro" "$value"
  [[ "$value" =~ ^[A-Za-z0-9._+-]+$ ]] || die "remote_wsl.distro contains characters unsafe for WSL invocation"
}

manifest_path="${SNAPSHOT_DIR}/codex-hermes-skill-migration-manifest-${TIMESTAMP}.txt"
bundle="${SNAPSHOT_DIR}/codex-hermes-skill-migration-${TIMESTAMP}.tgz"
dry_run="${DRY_RUN:-0}"

add_manifest_path() {
  local path="$1"
  if [ -e "${KIT_ROOT}/${path}" ]; then
    printf '%s\n' "$path" >>"$manifest_path"
  else
    kv "OPTIONAL_MISSING" "$path"
  fi
}

has_private_content() {
  local path="$1"
  LC_ALL=C grep -E '(/Users/[^[:space:]/]+/|[.]codex/(skills|plugins/cache)|ydmac|yd-pc|marce)' "$path" >/dev/null 2>&1
}

add_optional_public_path() {
  local path="$1"
  local full_path="${KIT_ROOT}/${path}"
  if [ ! -e "$full_path" ]; then
    kv "OPTIONAL_MISSING" "$path"
    return
  fi
  if has_private_content "$full_path"; then
    kv "OPTIONAL_SKIPPED_PRIVATE_CONTENT" "$path"
    return
  fi
  printf '%s\n' "$path" >>"$manifest_path"
}

build_bundle_manifest() {
  : >"$manifest_path"

  add_manifest_path "templates/hermes_soul_skill_routing_policy.md"
  add_manifest_path "templates/hermes_handoff_prompt.md"
  add_optional_public_path "docs/hermes-attach-shortlist.md"
  add_optional_public_path "docs/hermes-skill-migration-brief.md"

  if [ -d "${KIT_ROOT}/sources" ]; then
    (
      cd "$KIT_ROOT"
      find sources -type f \
        ! -path '*/.*' \
        ! -name '*.env' \
        ! -name '*.key' \
        ! -name '*.pem' \
        ! -name 'id_rsa' \
        ! -name 'id_ed25519' \
        ! -name '*.tgz' \
        ! -name '*.tar.gz' \
        ! -name '*.zip' \
        \( -name 'SKILL.md' -o -name '*.md' -o -name '*.yaml' -o -name '*.yml' -o -name '*.sh' -o -name '*.py' -o -name '*.ts' \) |
        while IFS= read -r source_path; do
          if has_private_content "${KIT_ROOT}/${source_path}"; then
            kv "OPTIONAL_SKIPPED_PRIVATE_CONTENT" "$source_path" >&2
          else
            printf '%s\n' "$source_path"
          fi
        done |
        LC_ALL=C sort >>"$manifest_path"
    )
  else
    kv "OPTIONAL_MISSING" "sources/"
  fi

  grep -qx 'templates/hermes_soul_skill_routing_policy.md' "$manifest_path" || die "Missing required SOUL policy template"
  grep -qx 'templates/hermes_handoff_prompt.md' "$manifest_path" || die "Missing required handoff prompt template"

  if grep -E '(^|/)(\.env|id_rsa|id_ed25519|known_hosts|.*[.]pem|.*[.]key)$|[.](tgz|tar[.]gz|zip)$' "$manifest_path" >/dev/null; then
    die "Bundle manifest contains a forbidden secret/archive path"
  fi

  (
    cd "$KIT_ROOT"
    COPYFILE_DISABLE=1 tar -czf "$bundle" -T "$manifest_path"
  )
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

print_dry_run() {
  kv "DRY_RUN" "1"
  kv "BUNDLE_MANIFEST" "$manifest_path"
  kv "BUNDLE_FILE" "$bundle"
  kv "BUNDLE_ENTRY_COUNT" "$(wc -l <"$manifest_path" | tr -d ' ')"
  sed 's/^/BUNDLE_ENTRY=/' "$manifest_path"
  cat <<'EOF'
REMOTE_ACTION=copy bundle to Windows public transfer path
REMOTE_ACTION=extract bundle into a temporary WSL handoff directory
REMOTE_ACTION=apply marker-bounded SOUL policy to ~/.hermes/SOUL.md
REMOTE_ACTION=remove only ~/.hermes/skills paths whose names contain portfolio-polisher
REMOTE_ACTION=run hermes skills list
REMOTE_ACTION=verify SOUL policy marker and portfolio-polisher exclusion
REMOTE_ACTION=run harmless hermes chat smoke test when Hermes supports it
EOF
  kv "LOG_FILE" "$log_file"
  pass "DRY_RUN built Hermes skill migration bundle manifest without remote writes"
}

build_bundle_manifest

if [ "$dry_run" = "1" ]; then
  print_dry_run
fi

alias_plain="${SSH_ALIAS_PLAIN:-workbox-plain}"
require_ssh_alias "SSH_ALIAS_PLAIN" "$alias_plain"

distro="${WSL_DISTRO:-$(identity_get remote_wsl.distro)}"
[ -n "$distro" ] || partial "No WSL distro in identity; run scripts/30_probe_windows_wsl.sh first"
require_distro_name "$distro"

transfer_name="codex-hermes-skill-migration-${TIMESTAMP}.tgz"
transfer_win_path="C:/Users/Public/${transfer_name}"
transfer_wsl_path="/mnt/c/Users/Public/${transfer_name}"
remote_root="~/codex-hermes-skill-migration-${TIMESTAMP}"

scp "$bundle" "${alias_plain}:${transfer_win_path}" >/dev/null

remote_wsl "set -euo pipefail
rm -rf ${remote_root}
mkdir -p ${remote_root}
tar -xzf '${transfer_wsl_path}' -C ${remote_root}
rm -f '${transfer_wsl_path}'"

remote_wsl "python3 - <<'PY'
from pathlib import Path
import shutil

home = Path.home()
root = home / 'codex-hermes-skill-migration-${TIMESTAMP}'
skills_root = home / '.hermes' / 'skills'
skills_root.mkdir(parents=True, exist_ok=True)

policy_path = root / 'templates' / 'hermes_soul_skill_routing_policy.md'
policy = policy_path.read_text()
soul = home / '.hermes' / 'SOUL.md'
soul.parent.mkdir(parents=True, exist_ok=True)
text = soul.read_text() if soul.exists() else '# Hermes Agent Persona\n'
start = '<!-- BEGIN HERMES SKILL ROUTING POLICY (migrated from Codex) -->'
end = '<!-- END HERMES SKILL ROUTING POLICY (migrated from Codex) -->'
if start in text and end in text:
    before = text.split(start)[0].rstrip()
    after = text.split(end, 1)[1].lstrip()
    text = before + '\n\n' + policy.strip() + '\n\n' + after
else:
    text = text.rstrip() + '\n\n' + policy.strip() + '\n'
soul.write_text(text)

removed = []
for path in sorted(skills_root.rglob('*portfolio-polisher*')):
    try:
        path.relative_to(skills_root)
    except ValueError:
        continue
    removed.append(str(path.relative_to(skills_root)))
    if path.is_dir():
        shutil.rmtree(path)
    elif path.exists():
        path.unlink()

print('SOUL_POLICY=APPLIED')
print('PORTFOLIO_POLISHER_REMOVED_COUNT=' + str(len(removed)))
PY"

skills_out="${SNAPSHOT_DIR}/hermes-skills-list-${TIMESTAMP}.txt"
if ! remote_wsl "hermes skills list" >"$skills_out" 2>&1; then
  cat "$skills_out"
  kv "HERMES_SKILLS_LIST" "$skills_out"
  kv "LOG_FILE" "$log_file"
  partial "hermes skills list failed after migration policy"
fi
cat "$skills_out"

if remote_wsl "if [ -d ~/.hermes/skills ]; then find ~/.hermes/skills -iname '*portfolio-polisher*' -print -quit | grep -q .; else false; fi"; then
  partial "portfolio-polisher path found under ~/.hermes/skills after exclusion"
fi

if remote_wsl "if [ -d ~/.hermes/skills ]; then grep -RIl 'portfolio-polisher' ~/.hermes/skills 2>/dev/null | grep -q .; else false; fi"; then
  partial "portfolio-polisher reference found under ~/.hermes/skills after exclusion"
fi

if ! remote_wsl "grep -q 'BEGIN HERMES SKILL ROUTING POLICY' ~/.hermes/SOUL.md && grep -q 'END HERMES SKILL ROUTING POLICY' ~/.hermes/SOUL.md"; then
  partial "SOUL policy markers missing after remote apply"
fi

if remote_wsl "hermes chat --help >/dev/null 2>&1"; then
  chat_out="${SNAPSHOT_DIR}/hermes-chat-smoke-${TIMESTAMP}.txt"
  if remote_wsl "command -v timeout >/dev/null 2>&1 && timeout 30s bash -lc \"set -o pipefail; hermes chat -q 'Reply with HERMES_SKILL_MIGRATION_SMOKE only.' 2>/dev/null | head -n 5 | grep -F 'HERMES_SKILL_MIGRATION_SMOKE'\"" >"$chat_out" 2>&1; then
    kv "HERMES_CHAT_SMOKE" "$chat_out"
  else
    kv "HERMES_CHAT_SMOKE" "skipped_or_failed"
  fi
else
  kv "HERMES_CHAT_SMOKE" "unavailable"
fi

kv "SOUL_POLICY" "PASS"
kv "PORTFOLIO_POLISHER" "EXCLUDED"
kv "BUNDLE_MANIFEST" "$manifest_path"
kv "HERMES_SKILLS_LIST" "$skills_out"
kv "LOG_FILE" "$log_file"
pass "Hermes skill migration policy applied"
