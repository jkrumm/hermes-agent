# Morning Briefing — Hermes Cron Job

Source-of-truth for the morning briefing prompt. **This file is documentation, not auto-loaded.** Hermes cron jobs live in `~/.hermes/cron/jobs.json`, created via `hermes cron create` or the `cronjob` tool. Update both this file and the live job when iterating.

## Job Spec

| Field | Value |
|-|-|
| Schedule | `0 7 * * 1-5` (07:00 weekdays, Europe/Berlin) |
| Skills | `argo-api`, `work` |
| Pre-run script | `briefing-context.py` (lives in `~/.hermes/scripts/`, source in `scripts/` here) |
| Deliver | `local` (job is paused; resuming needs a delivery surface choice — an ntfy topic or Iris) |
| Name | `Morning briefing` |

## Create / Update

```bash
# Create
hermes cron create "0 7 * * 1-5" "$(cat ~/SourceRoot/hermes-agent/cron/morning-briefing.prompt.txt)" \
  --skill argo-api \
  --skill work \
  --script briefing-context.py \
  --name "Morning briefing" \
  --deliver local --failure-deliver local

# Trigger immediately for testing
hermes cron run <job_id>

# Edit prompt only
hermes cron edit <job_id> --prompt "$(cat ~/SourceRoot/hermes-agent/cron/morning-briefing.prompt.txt)"
```

`--script briefing-context.py` is a *bare filename* — Hermes resolves it under `~/.hermes/scripts/` and rejects absolute paths that escape that directory.

The prompt is kept as a separate `.prompt.txt` file (sibling to this doc) so it can be piped into the CLI without escaping.

## What It Does

Every weekday at 07:00 a fresh Hermes session:

1. Pre-run script (`briefing-context.py`) emits `BRIEFING_CITY=…` (unused by the prompt) + `BRIEFING_SUPPRESSED=true|false` from `briefing-state.json`, then the `briefing-coverage.py` block (dated and dateless TickTick tasks, GitHub backlog) and project narratives. On vacation the agent short-circuits with `[SILENT]`.
2. Fires 5 parallel calls — `/uptime-kuma/monitors`, personal calendar, **IU work calendar (`/m365/calendar/upcoming`, the only work signal)**, `/daily-metrics/series` (Garmin), `/workouts` (strength)
3. Composes a structured German Markdown body (emoji-headed sections, bullet lists) — including a `:weight_lifter: Gesundheit & Training` section with recovery trend, last workout and a synthesized coaching line
4. Composes a separate German narrative (under 180 words, five paragraphs)
5. Calls TTS on the narrative → MP3 + `MEDIA:` tag
6. Returns the structured text body + `MEDIA:` tag — the delivery surface gets both text and audio attachment

## Tone & Format

**Text body (Markdown, German):**
- Sections: Termine → Infrastruktur → Gesundheit & Training → GitHub → Projekte → Aufgaben
- Emoji shortcode headers (`:date:`, `:hammer_and_wrench:`, `:weight_lifter:`, `:cat:`, `:robot_face:`, `:checkered_flag:`)
- Bullet lists with `-`, project emojis for tasks (`:briefcase:`, `:house:`, `:innocent:`)
- Concise: short dates ("17. Apr"), one-line bullets where possible

**Audio narrative (German, separate text — only fed to TTS):**
- Warm conversational, no greeting / no name
- Five paragraphs: Auftakt, Termine, Infrastruktur, **Körper+Training**, Aufgaben+GitHub
- Times spoken naturally ("Viertel nach neun"); weights spelled out ("neunzig Kilo")
- under 180 words

## Iteration Notes

- Default language is German. Switch to English by editing the prompt if preferred.
- If the briefing feels too long, ask the agent to keep it under 60s spoken (~150 words).

## Location + vacation state

Two files in `scripts/` here:

- **`briefing-state.json`** — *gitignored*, runtime state. Edited locally; never commits. Schema: `{"city": "Munich", "vacation_until": null}`. `make setup` seeds this from the example on first install if it doesn't exist; subsequent edits stay local.
- **`briefing-state.example.json`** — *tracked*, canonical default. Reference for the schema and a fresh-install seed.
- **`briefing-context.py`** — pre-run script. Reads `briefing-state.json` and emits one of:
  - `BRIEFING_CITY=<value>` + `BRIEFING_SUPPRESSED=false` (normal day)
  - `BRIEFING_SUPPRESSED=true` + `BRIEFING_REASON=...` (vacation active)
  - If the state file is missing entirely, emits `BRIEFING_CITY=Munich` + `BRIEFING_SUPPRESSED=false` and continues.

The cron job is wired with `--script briefing-context.py`. The prompt's *Step 0* tells the agent to read `## Script Output` and short-circuit with `[SILENT]` when suppressed.

Workflow:
- Vacation 5–15 May: set `"vacation_until": "2026-05-15"`. Briefing skips until 16 May, then auto-resumes. **No commit needed.**
- For one-off skips, `hermes cron pause <id>` is simpler — no state file edit needed.

## Garmin ↔ strength training integration (current state)

The two data sources are siloed:

- **Garmin daily metrics** (`/daily-metrics/series`) capture sleep, HRV, body battery, stress, resting HR, `vigorousIntensityMin`, `moderateIntensityMin`. Sync is overnight + on-demand from the watch — at 07:00 last night's sleep score is often missing (use the most-recent non-null value).
- **Strength workouts** (`/workouts`) are manually logged via the argo API. Exercises are pinned to four categories (`push`, `pull`, `legs`, `hinge`). No row-level link to a Garmin activity.
- Garmin's auto-detection rarely catches strength sessions as `vigorous_intensity_min` — a bench press session shows up as 0 vigorous minutes if the watch wasn't started in Strength mode.

The morning briefing bridges this in *prompt-space* (the LLM looks at last-workout date + recovery state and synthesizes a coaching line), not in the data layer. Future work, if useful: a sync that promotes a logged workout into a Garmin "Strength Training" activity, or pulls Garmin Training Readiness / Training Status fields when those land in `garmin-sync`.
