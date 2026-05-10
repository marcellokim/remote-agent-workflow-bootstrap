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
