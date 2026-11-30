# Argo API surface — personal, work and what reaches briefings

Argo runs natively on the Mac mini (since 2026-10-30); the base URL `https://argo.jkrumm.com/api` is unchanged. Argo is for analysis (owner, 2026-10-30): Hermes uses no ticket, wiki, merge-request, mail, container or ad-hoc SQL route, and no weather route. Container state and logs go over SSH (`scripts/hermes-ops.sh`).

`skills/argo-api/SKILL.md` endpoint tables are regenerated from `https://argo.jkrumm.com/api/openapi/json` by the homelab `/docs` skill. The skill splits the surface three ways: **personal** (`argo-api`) — Garmin Health, Strength, **WalkingPad**, Productivity, Infrastructure (UptimeKuma), **Reading**, **Usage Tracking**, System; **work** (`work` skill) — M365; and **not-agent-facing** — **AI Gateway** (`/ai/v1/*`, the model+audio proxy Hermes bypasses by hitting its brain + the agent-workflows audio door directly). Domain skills (infrastructure, tasks, capture, schedule, work, garmin-health, strength, walking-pad) are updated in the same pass if their endpoints changed. Reading (`/reading/*`) is owned by the standalone `reading` skill; the `agw-research` skill runs `agw research`, not Argo.

**Work surface (IU) — `work` skill.** Read-only **M365**: Outlook calendar, Teams chats + channels, the curated `/m365/important` alerts feed. The skill is **personal-orientation, never team-facing** — it never sends Teams messages, posts Outlook mail, or speaks for / pings teammates.

**What's wired into briefings vs ad-hoc-only.** Both briefings carry exactly one work signal, the Outlook calendar merged with the personal calendar under an `:office:` prefix (the morning briefing today's, the evening report tomorrow's). **Everything else on the work surface is ad-hoc-only** — `/m365/important`, `/m365/chats` + `/teams/.../channels/.../messages` — never wired into briefings, never into the watchdog (watchdog is personal apps + infra alerts only). Errors: `503 M365 not authenticated …` → tell the user to run `bun m365:auth:prod` from `~/SourceRoot/argo`.

**Briefing inputs.** TickTick tasks reach both briefings through the pre-run script `scripts/briefing-coverage.py` (overdue, due soon, dateless P5, backlog), not through a call in the prompt. Neither briefing has a weather section.

**Split: garmin-health vs strength.** Garmin Health owns passive measurements (`/daily-metrics/series`, `/recovery`, `/training-load`, `/fitness-direction`, `/activities`, `/weight-log`, `/user-profile`). Strength owns active lifting (`/workouts`, `/exercises`) plus the 13-endpoint `/workouts/summary/*` analytics suite (e1RM, INOL, ACWR per-exercise, MEV/MAV/MRV landmarks, deload-signal, readiness). The cross-skill bridge is `/workouts/summary/readiness` — it joins Garmin recovery + strength fatigue debt and lives in `strength`. Note `weight-log` + `user-profile` are tagged Garmin Health in the live OpenAPI even though they're physically distinct from daily metrics; respect that grouping in cross-references.

**API secret:** `op://common/api/SECRET` (account `tkrumm`) — wired in `.env.tpl`.

**WalkingPad + Usage Tracking (ad-hoc only).** Two Argo domains live in `argo-api`: **WalkingPad** (`/walking-pad/*` — treadmill sessions, streak, pace; `references/walking-pad.md`; read-only — the device ingests sessions) answers "how far did I walk"; **Usage Tracking** (`/usage/*` — AI token/cost KPIs across all sources) answers "what have I spent on AI". Both are **ad-hoc only** — never wired into briefings or the watchdog (consistent with the watchdog-personal-only + briefing-work-scope rules). `/ai/v1/*` (AI Gateway) is infra Hermes never calls — see the argo-api taxonomy.

<!-- MOVED-ARGO: the root AGENTS.md section "Homelab API integration" moved here and is folded into the text above -->
