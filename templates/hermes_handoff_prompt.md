# Hermes Skill Migration Handoff

You are migrating selected Codex-origin skill material into Hermes from a prepared handoff bundle.

Rules:
- Preserve existing Hermes skills when names collide.
- If a Codex-origin skill duplicates an existing Hermes skill, keep the existing Hermes skill as the source of truth and add only missing reinforcement guidance when it is clearly useful.
- Remove duplicate migrated residue after collision resolution.
- Do not migrate `portfolio-polisher`.
- Do not migrate Codex App-only tools, connector-only skills, browser/computer-use plugin skills, GitHub plugin skills, or artifact-runtime skills unless explicitly requested.
- Apply `templates/hermes_soul_skill_routing_policy.md` to `~/.hermes/SOUL.md` as global context, not as a normal skill.
- Prefer Hermes-native skill metadata and commands over Codex-only or OMX-only tool names.
- Copy support files only when they are portable, non-secret, and actually referenced by the migrated skill.
- Verify with `hermes skills list`, a `portfolio-polisher` absence check, a duplicate-name check when migrated skills are copied, and a harmless `hermes chat` smoke test when available.

Report:
- copied skills
- adapted skills
- collisions resolved
- skipped skills
- exact changed files
- exact verification commands
- residual risks
