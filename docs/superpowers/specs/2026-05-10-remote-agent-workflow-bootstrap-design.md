# Remote Agent Workflow Bootstrap Kit Design

Date: 2026-05-10

## Purpose

Build a portable bootstrap kit that lets a fresh macOS machine with only Codex installed reconstruct a remote agent workflow:

```text
Mac Codex -> Tailscale -> SSH -> Windows OpenSSH -> WSL2 Ubuntu -> Hermes/Codex
```

The kit is not a machine image. It is an agent-facing master prompt plus scripts, templates, config contracts, logs, snapshots, and reports that let a new Codex agent discover the current environment, repair missing pieces, verify the full workflow, and publish the finished kit as an open-source GitHub repository.

## Primary Deliverable

The main deliverable is a reusable bootstrap pack:

```text
recovery-workspace/
  MASTER_PROMPT.md
  README.md
  LICENSE
  config/
    identity.schema.yaml
    known-good-hints.yaml
    recovery-policy.yaml
  scripts/
    00_collect_mac_state.sh
    10_discover_tailscale_targets.sh
    20_setup_ssh_workbox.sh
    30_probe_windows_wsl.sh
    40_bootstrap_hermes.sh
    50_configure_hermes_gateway.sh
    60_migrate_codex_skills_to_hermes.sh
    90_end_to_end_verify.sh
  templates/
    ssh_config_block.template
    hermes_soul_skill_routing_policy.md
    hermes_handoff_prompt.md
    polkit_hermes_gateway.rules
  reports/
    .gitkeep
  logs/
    .gitkeep
  snapshots/
    .gitkeep
```

`MASTER_PROMPT.md` is the orchestration contract for a future Codex agent. The scripts and templates are the execution substrate. The pack should work for the current user and be portable to other macOS users, different Mac models, different Tailscale hostnames, different Windows usernames, and different WSL Ubuntu distro names.

## Authority Model

The master prompt instructs Codex to run autonomously for safe, reversible, local or remote diagnostic and repair work.

Codex must ask the user only for:

- Tailscale login or auth steps.
- SSH key passphrase or key creation approval when no usable key exists.
- sudo password or interactive privilege grant.
- External account writes.
- Destructive actions such as deletion, reset, reinstall that would discard state.
- GitHub repository publication details if not already specified.

The user has requested that the finished kit be published as open source on GitHub after it is built and verified. The implementation plan must include a final publication phase with secret scanning and explicit evidence before push.

## Portability Rules

No implementation may assume:

- macOS username.
- absolute `/Users/<name>` path.
- Windows username.
- Tailscale hostname.
- SSH key path beyond standard defaults.
- WSL distro name.
- Hermes install path.

All user-specific values must be discovered and written to `config/identity.yaml`, generated from `config/identity.schema.yaml`. Known-good values from the current environment may appear only as examples or hints.

All paths in scripts should use `$HOME`, detected workspace roots, or discovered remote home directories.

## Config Contracts

### `config/identity.schema.yaml`

This file defines the discovered identity shape. During execution, scripts write `config/identity.yaml`.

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

### `config/known-good-hints.yaml`

This file stores non-authoritative examples.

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

### `config/recovery-policy.yaml`

This file fixes safety and scope.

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

## Master Prompt Execution Model

`MASTER_PROMPT.md` is structured into phases:

```text
Phase 0 - Workspace and Policy Load
Phase 1 - Mac Baseline Discovery
Phase 2 - Tailscale Discovery and Recovery
Phase 3 - SSH Identity and Alias Recovery
Phase 4 - Windows Host and WSL2 Probe
Phase 5 - Hermes Bootstrap or Repair
Phase 6 - Hermes Gateway Service and Polkit Repair
Phase 7 - Codex-to-Hermes Skill Migration
Phase 8 - End-to-End Interop Verification
Phase 9 - Open-Source Publication Readiness
Phase 10 - Final Report and Residual Risk
```

Each phase has the same contract:

- `Goal`: required end state.
- `Inputs`: files, hints, credentials, or previous phase outputs.
- `Actions`: script or command path.
- `Evidence`: log and snapshot files required.
- `Repair`: safe recovery attempts.
- `Escalate`: exact conditions requiring user action.
- `Stop Condition`: proof required before the next phase.

The master prompt must classify each phase as:

- `PASS`: verified.
- `REPAIRED`: issue found, fixed, and verified.
- `USER-ACTION-REQUIRED`: blocked by auth, credentials, sudo, or external UI.
- `OPTIONAL-MISSING`: optional component such as remote Codex CLI is absent.
- `BLOCKED`: no safe recovery path remains.

## Script Contracts

All scripts:

- Avoid destructive commands.
- Avoid printing secret values.
- Write logs to `logs/<script-name>-<timestamp>.log`.
- Write snapshots to `snapshots/` when state is inspected.
- End stdout with `RESULT=<PASS|FAIL|PARTIAL>`.
- Emit machine-readable key-value summaries for downstream phases.

### `00_collect_mac_state.sh`

Detects macOS version, shell, workspace root, and availability of `tailscale`, `ssh`, `scp`, `rsync`, `git`, and `python3`. It does not install missing tools.

### `10_discover_tailscale_targets.sh`

Uses `tailscale status --json` when available, extracts candidate remote hosts, compares with known-good examples, and records the selected host in `identity.yaml`. It asks for Tailscale login only when discovery cannot proceed.

### `20_setup_ssh_workbox.sh`

Backs up `~/.ssh/config`, inserts or updates only a marker-bounded block, validates `workbox-plain`, and creates a `workbox` alias for WSL entry. If alias names collide, it creates a portable alternative such as `workbox-<short-host>`.

### `30_probe_windows_wsl.sh`

Uses `ssh <plain-alias>` to prove Windows shell access, runs `wsl.exe -l -v`, selects an Ubuntu-like distro, and proves WSL bash access with `uname`, `whoami`, and `$HOME`.

### `40_bootstrap_hermes.sh`

Detects Hermes inside WSL. If missing, it follows the official installation path available at execution time. If present, it checks version, enables update backup, runs update when appropriate, and verifies `hermes config check`.

### `50_configure_hermes_gateway.sh`

Discovers whether `hermes-gateway.service` is a system or user unit. For system units, it applies a templated Polkit rule allowing the discovered WSL user to manage only that Hermes gateway unit. It verifies `systemctl restart hermes-gateway.service` as the normal user and confirms `active`.

### `60_migrate_codex_skills_to_hermes.sh`

Discovers Codex skill roots, migrates only portable/high-value skills, excludes `portfolio-polisher`, resolves conflicts by preserving existing Hermes skills and adding only missing reinforcements, removes migration residue, and applies the global skill routing policy to `~/.hermes/SOUL.md` with markers.

### `90_end_to_end_verify.sh`

Proves the whole path: Mac -> SSH -> Windows -> WSL -> Hermes. It runs `hermes skills list`, a `hermes chat` smoke test, and remote Codex CLI smoke test when Codex CLI is present. Missing remote Codex is reported as `OPTIONAL-MISSING`, not a hard failure unless the policy changes.

## Template Contracts

### `templates/ssh_config_block.template`

Provides marker-bounded SSH aliases. Variables are discovered values, not fixed names.

### `templates/hermes_soul_skill_routing_policy.md`

Contains the global Hermes skill routing policy:

- Inspect available skills for nontrivial tasks.
- Load clearly relevant skills with `skill_view(name)`.
- Treat explicit slash skills as deterministic.
- Classify safety, authority, surface, process need, and required proof.
- Do not load unrelated skills.
- Verify before claiming completion.

### `templates/polkit_hermes_gateway.rules`

Allows only the discovered WSL user to start, stop, restart, reload, or try-restart only the discovered Hermes gateway service.

### `templates/hermes_handoff_prompt.md`

Tells remote Hermes how to migrate Codex skills, preserve existing Hermes skills, exclude `portfolio-polisher`, apply the global routing policy, and smoke test the result.

## Open-Source Publication Requirements

The finished kit should be publishable as a public GitHub repository.

Before publication:

- Add a clear `README.md`.
- Add `LICENSE`; default recommendation is MIT unless the user chooses otherwise.
- Add `.gitignore` for logs, snapshots, generated `identity.yaml`, archives, and secrets.
- Run a local secret scan with available tools or fallback regex checks.
- Confirm no private keys, auth tokens, Discord tokens, Hermes `.env` values, or personal logs are staged.
- Keep known-good values as examples only, not required configuration.
- Commit with a concise decision-oriented message.
- Create a public GitHub repository only after the kit is built and verified.

Publication is an external write. The user has requested it, but the executing agent must still report the exact repository name, staged files, and secret-scan evidence before the final push if any ambiguity remains.

## Success Criteria

The project is complete when:

- `MASTER_PROMPT.md` exists and fully describes autonomous execution.
- All config, script, and template files exist.
- The scripts pass shell syntax checks.
- The bootstrap flow has been exercised against the available current environment or has a documented blocker.
- `identity.yaml` generation is proven without hardcoded local assumptions.
- Hermes config, gateway, skill migration, and global skill routing policy are verified when remote access is available.
- `reports/final-recovery-report.md` exists with evidence.
- The repository is ready for public GitHub publication with no secrets in tracked files.

## Final Report Format

`reports/final-recovery-report.md` uses this format:

```md
# Remote Agent Workflow Recovery Report

## Summary
PASS / PARTIAL / BLOCKED

## Discovered Identity
...

## Restored Workflow
Mac Codex -> Tailscale -> SSH -> Windows -> WSL2 -> Hermes/Codex

## Verification Evidence
- command
- result
- log path

## Changes Made
- local Mac
- remote Windows
- remote WSL
- Hermes

## Secrets Handling
No secret values were written to recovery workspace.

## Optional Missing
...

## User Action Required
...

## Residual Risk
...
```

## Non-Goals

- Do not preserve or publish secrets.
- Do not make `portfolio-polisher` part of the migration scope.
- Do not create the held `coder` profile.
- Do not assume the current user's Mac username or home path.
- Do not require the current Tailscale hostname, Windows username, or WSL distro name.
- Do not turn this into a full device management or MDM system.
