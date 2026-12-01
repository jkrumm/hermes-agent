---
name: briefing-tts
description: "TTS audio synthesis via the agent-workflows audio door (http://127.0.0.1:7792/v1) — Gemini 3.8 Flash TTS for briefings/long-form (prepped, titled), Gemini 3.8 Flash-Lite for short replies, voice \"Charon\", OpenAI-compatible /v1/audio/speech. Use for any spoken output: morning/evening briefings, voice memos, ad-hoc TTS."
version: 2.0.0
metadata:
  hermes:
    tags: [tts, audio, briefing, gemini, audio-door, mp3, voice]
    related_skills: [argo-api]
---

# Briefing TTS

Audio synthesis via the agent-workflows audio door on this machine, OpenAI-compatible
`/v1/audio/speech`. The door routes by **model id** and owns everything behind it (prep LLM,
chunking, concatenation, title); the caller sends the whole text in one request.
This skill exists because the native `text_to_speech` tools are NOT reliably
registered in every session (especially cron), so it calls the door directly
via urllib/curl. Same pattern works interactively and in cron.

**API base:** `http://127.0.0.1:7792/v1` (loopback only; the mini's LaunchAgent `com.jkrumm.agent-workflows-audio`)
**Auth:** bearer = the `hermes=` door token, read from its local file inside the same command (the
patterns below): terminal commands do not get it as a variable
(`references/audio-door-troubleshooting.md`). Never print or write it.
**Health:** `GET http://127.0.0.1:7792/health` → `{"status":"ok","version":"…"}` (no auth)
**Run record:** every response carries `agw-run-id`; `agw run status <id>` shows caller, route, cost.

---

## Which model

| Use | `model` | What the door does | Latency |
|-|-|-|-|
| Briefings, long-form, anything worth listening to | `audio.tts.gemini-flash` (Gemini 3.8 Flash TTS) | prep LLM (spoken-form numbers, ≤~1,000-char sentence-aligned chunks, `<short pause>`/`<long pause>` tags, **title**), per-chunk synth, one continuous MP3 | ~5 s for ~30 s of audio |
| Short replies, confirmations | `audio.tts.gemini-flash-lite` (Gemini 3.8 Flash-Lite TTS) | one synthesis call, deterministic number normalisation, no title | first audio ~0.7 s |

Voice is `Charon` for both (Gemini prebuilt voices; request shapes, tag vocabulary and traps:
`modelpick/docs/gemini-tts.md`). The chat/desktop reply path uses Flash-Lite through
`config.yaml` → `tts.openai`; this skill is the briefing path and pins `audio.tts.gemini-flash`
explicitly. `model` is an agent-workflows **route id** (`agw routes`), so the concrete Gemini
version is chosen centrally in the route table, never in this repo. Gemini has no `speed` parameter — pace is the door's constant style string.
ElevenLabs ids (`elevenlabs/v3`, `elevenlabs/flash-v2.5`, voice `Mark`) still work as a fallback.

---

## Endpoint

`POST /v1/audio/speech`

```json
{
  "model": "audio.tts.gemini-flash",
  "voice": "Charon",
  "input": "the whole briefing text — do not pre-chunk",
  "response_format": "mp3"
}
```

Returns raw MP3 bytes — no base64 wrapping, write directly to file. Optional
fields: `language` (`de`/`en`, else auto-detected from the text). `speed` and `instructions` are ElevenLabs-lane only.
A model id the door has no route for is silently remapped to its default, so a
typo won't error — check the id.

Response header **`X-Audio-Title`** (URL-encoded, prepped models only) carries a 3–6-word
title the prep LLM derived from the content, in the text's language — use it for
the filename when no convention below applies.

---

## Pitfalls

### 1. Don't chunk on the caller side anymore
The old Gemini backend 503'd on long text, so this skill used to split into
40–80-word pieces and concatenate MP3 bytes. The door chunks
server-side (same style string per chunk) — sending pieces yourself now
*hurts* (no continuity, no title, repeated prep). One request, whole text.

If a request 502s with `proxy_error`, the upstream failed for that call — retry
once; if health is fine but every request fails, see
`references/audio-door-troubleshooting.md`.

### 3. Chapter pauses: blank line + `<long pause>` (~2.5 s)
Measured 2026-10-27 on the chat lane (`gemini-3.8-flash-lite-tts`) with three short
blocks, `ffmpeg silencedetect` + STT round-trip (`voxtral-mini-transcribe-3-0`):

| Separator between blocks | inter-block silence |
|-|-|
| plain space / one sentence | 0.5–0.7 s |
| blank line (`\n\n`) only | 0.8–0.9 s |
| `<short pause>` inline | ~1.2 s |
| `<long pause>` inline | ~1.6–1.7 s |
| **`\n\n<long pause>\n\n` on its own line** | **2.3–3.2 s** |

The tag is allowlisted on the chat lane and never spoken (STT transcript clean). This is
the recipe when a listener needs a beat to think between chapters (status reports, per-
project rundowns). Never use "..." — ellipses merge words. On the prepped briefing model
the prep LLM places its own tags; there `<long pause>` alone already yields ~2 s.

Verify any new pacing claim the same way instead of guessing: synth, then
`ffmpeg -af silencedetect=noise=-35dB:d=0.2`, then transcribe the file back.

### 4. `text_to_speech` / `text_to_speech_fast` tools aren't always registered
Not reliably available in every session, especially cron. Call the door
directly via curl or `urllib.request` — don't depend on the native tool.

---

## Canonical Pattern — One Request

Write a Python script, run it:

```python
import json, urllib.request, urllib.parse, os

AUDIO_DIR = "/Users/jkrumm/.hermes/cache/audio"
os.makedirs(AUDIO_DIR, exist_ok=True)
DOOR = next(l[7:].strip() for l in open(os.path.expanduser("~/.agent-workflows/data/door-tokens")) if l.startswith("hermes="))

text = """Guten Morgen. Heute ist ... (the whole briefing, plain prose, no markdown)"""

payload = json.dumps({
    "model": "audio.tts.gemini-flash",
    "voice": "Charon",
    "input": text,
    "response_format": "mp3",
}).encode("utf-8")

req = urllib.request.Request(
    "http://127.0.0.1:7792/v1/audio/speech",
    data=payload,
    headers={
        "Content-Type": "application/json",
        "Authorization": f"Bearer {DOOR}",
    },
    method="POST",
)
with urllib.request.urlopen(req, timeout=180) as resp:
    audio = resp.read()
    title = urllib.parse.unquote(resp.headers.get("X-Audio-Title", "") or "")

out_path = os.path.join(AUDIO_DIR, "Morning Briefing Thu 14.05.26.mp3")  # see conventions below
with open(out_path, "wb") as f:
    f.write(audio)
print(f"{len(audio)} bytes, title={title!r} -> {out_path}")
```

For a short phrase, a curl one-liner on Flash-Lite:

```bash
sed -n 's/^hermes=\(.*\)/header = "Authorization: Bearer \1"/p' ~/.agent-workflows/data/door-tokens |
curl -s -K - -X POST http://127.0.0.1:7792/v1/audio/speech \
  -H "Content-Type: application/json" \
  -d '{"model":"audio.tts.gemini-flash-lite","voice":"Charon","input":"Erledigt.","response_format":"mp3"}' \
  -o /tmp/short.mp3
```

---

## MEDIA Tag

Append at the **very end** of the text body:
```
MEDIA:/Users/jkrumm/.hermes/cache/audio/filename.mp3
```
The delivery system picks it up and attaches the MP3. (The native
`text_to_speech` tool names its output from the door's `X-Audio-Title`
header instead — see `docs/patches.md`'s `tts-tool-audio-title.patch`
note. With the urllib pattern above you name the file yourself, per the
conventions below, and can fall back to the header title for ad-hoc audio.)

---

## Output filename conventions

| Report type | Pattern | Example |
|-|-|-|
| Evening (German) | `Abend <Weekday> <HH> <DD.MM.YY>.mp3` | `Abend Mittwoch 22 13.05.26.mp3` |
| Morning (German) | `Morning Briefing <Day> <DD.MM.YY>.mp3` | `Morning Briefing Thu 14.05.26.mp3` |
| Ad-hoc / weather | `Wetter_<Weekday>_<DD.MM.YY>.mp3` | `Wetter_Mittwoch_10.06.26.mp3` |

All files saved to `/Users/jkrumm/.hermes/cache/audio/`.

---

**Reference files:**
- `references/audio-door-troubleshooting.md` — architecture, auth, health, error patterns, run lookup
- `references/morning-briefing-edge-cases.md` — content edge cases observed while assembling the morning/evening briefing narrative (calendar, GitHub, watchdog, meeting overlap)
