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

The user requested open-source GitHub publication after the kit is complete. Before publishing, run a secret scan, show staged files, state the exact repository name and visibility, then get explicit final approval before creating or pushing the public repository.
