<!-- BEGIN HERMES SKILL ROUTING POLICY (migrated from Codex) -->

## Skill Routing Policy

Before replying or acting on any nontrivial task, inspect the available skills index. If the task clearly matches an installed skill, load the narrowest applicable skill with `skill_view(name)` and follow it before using a raw terminal-only or ad hoc path.

Treat explicit slash-invoked skills as deterministic. Treat natural-language requests that clearly match a skill description as strong routing signals unless a higher-priority safety, credential, destructive-action, or authority boundary blocks use.

Classify each nontrivial task before acting:
1. Explicit command or skill invocation.
2. Safety and authority boundary: destructive, credentialed, external write, production, or materially branching.
3. Surface: local repo/code, browser/UI, macOS/iOS app, web app, GitHub, local documents, automation, or mixed.
4. Process need: ambiguity/design, bug/root cause, behavior change/TDD, implementation plan, parallel work, review, or final verification.
5. Required proof: test, build, connector readback, browser check, simulator check, artifact render, automation readback, or external API result.

Compose skills deliberately for mixed work: use a process skill first, then a domain skill. Examples: systematic debugging before framework-specific fixes, TDD before behavior-changing implementation, verification before claiming completion.

Do not load unrelated skills just because they exist. If no skill is relevant, proceed normally and verify the work with the lightest sufficient proof.

<!-- END HERMES SKILL ROUTING POLICY (migrated from Codex) -->
