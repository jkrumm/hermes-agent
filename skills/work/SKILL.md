---
name: work
description: IU work surface — Outlook calendar, Teams chats/channels and curated Teams alerts, read-only. Personal assistant only, never team-facing. No ticket, wiki or merge-request access.
version: 2.0.0
metadata:
  hermes:
    tags: [work, iu, calendar, teams, outlook, meetings]
    related_skills: [capture, argo-api]
---

# Work (IU)

Johannes's **personal** work assistant over his IU systems via the Argo API, tag **M365**.

**Base URL:** `https://argo.jkrumm.com/api`
**Auth:** `Authorization: Bearer $HOMELAB_API_KEY`

## Scope (read first)

- **Read** the Outlook calendar and Teams. Nothing here writes.
- **Not available:** tickets and sprints, the team wiki, merge requests and releases, Outlook mail, the team roster. Say so in one line and don't look for another route; for a message or ticket text, offer a draft he can paste.
- **Personal only.** Never push or ping teammates, write standup notes or stakeholder summaries, or speak as Johannes to anyone but Johannes. Team-facing requests ("ping the team", "remind everyone", "let X know"): decline, ask whether a personal note would do, or offer draft text he can paste himself — Hermes never speaks for teammates.
- **Reporting:** report per SOUL.md.

## When to route here

- **Calendar:** "next IU meeting", "Teams link for X", "do I have time on Friday for work", "wann hab ich Zeit"
- **Teams chats/channels:** "what's in the alerts chat", "messages in #team-foo", "what did X say in Teams"
- **Cross-system:** "what should I focus on today", "my work overview" (calendar + curated alerts)

**Personal calendar** (Google) → `argo-api` → `references/schedule.md`. **Outlook mail** → intentionally not exposed; decline.

## Recurring-question playbook

| Question | Call chain |
|-|-|
| "What should I focus on?" / "My work overview" | In parallel: `/m365/calendar/upcoming?days=2`, `/m365/important?top=3&limit=30`. Rank: calendar today, then labeled alerts with new messages since last check |
| "Important Teams messages?" / "What's in chat / channel X?" | `references/m365-teams.md` |
| "Upcoming work meetings?" | `/m365/calendar/upcoming?days=N` (default 14, max 60) — UTC, see `references/gotchas.md` |
| "Wann hab ich Zeit diese Woche?" | `/m365/calendar/upcoming?days=7` (work) + personal `GET /calendar` via `argo-api` (`references/schedule.md`); merge timelines, find gaps ≥30 min |
| "Send a Teams message to X" / "Reply to that meeting invite" | Decline politely — these write paths are not exposed. Offer to draft the text for Johannes to paste |

## Read commands

```bash
# Work calendar
curl -s -H "Authorization: Bearer $HOMELAB_API_KEY" "https://argo.jkrumm.com/api/m365/calendar/upcoming?days=2"

# Curated Teams alerts
curl -s -H "Authorization: Bearer $HOMELAB_API_KEY" "https://argo.jkrumm.com/api/m365/important?top=3&limit=30"
```

More Teams curls: `references/m365-teams.md`.

## References (load on demand, paths relative to this skill)

- `references/response-shapes.md` — field contract for the calendar and the curated alerts feed
- `references/m365-teams.md` — calendar, curated `/m365/important`, chats/channels, M365 curls
- `references/gotchas.md` — UTC calendar warning, response-wrapper / `jq length` trap, paging caps, failure modes (503 etc.)
