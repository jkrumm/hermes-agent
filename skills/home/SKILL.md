---
name: home
description: Control and diagnose Apple Home (HomeKit) — lights, outlets, sensors, scenes, automations, accessories showing "No Response" — via the `home` CLI (HomeClaw on this mini). Use when Johannes asks to switch lights, run a scene (Chill, Hell, TV, Aus, Arbeit, Bett Hell, Bett Dunkel), asks what is on, what is broken or offline in the home, about motion sensors, Hue, Eve, Meross, or the dog-alone lighting (Nami). Also the two TVs (`home tv`) and music or podcasts on Spotify (`home audio`).
version: 1.0.0
metadata:
  hermes:
    tags: [home, homekit, apple-home, lights, scenes, smart-home, hue, eve]
    related_skills: [human-queue]
---

# Home — Apple Home via HomeClaw

`home` (`~/.local/bin/home`, repo `~/SourceRoot/home`) wraps `homeclaw-cli`,
which talks to the HomeClaw app running in this mini's GUI session. Output is
JSON when piped.

```bash
home doctor                      # not responding, low battery, drop-offs (24 h)
home scenes                      # [{name, id, rooms, action_count}]
home trigger "Chill"             # run a scene
home device-map                  # rooms, semantic types, aliases — read before acting on a name
home list --room Wohnzimmer      # accessories + state
home get "Sofa"
home set "Sofa" power true       # power | brightness 0-100 | color_temperature
home set "Sofa" brightness 40 --dry-run
home automations                 # automations get "<name>" for detail
home events --since 1d           # what changed, what dropped off
```

## TV and music

`home tv` drives the two TV rooms: `unten` (downstairs: Samsung, Apple TV, LG soundbar) and `oben` (upstairs: Sony TV, Google TV box, Ultimea soundbar). Each command prints one JSON object with `ok`, `steps` and `state`.

```bash
home tv status [room]
home tv <room> on [youtube|jellyfin]       # TV, soundbar input, optional app
home tv off                                # every room, unten then oben
home tv <room> off                         # one room
home tv <room> app <youtube|jellyfin>      # the TV must be on
home tv <room> open <url>                  # a link; the TV must be on
home tv <room> volume up [n] | down [n] | mute | <0-15>   # absolute level: oben only
home tv <room> key <name>...               # home back up down left right select play_pause
home tv <room> ir <code>...                # stored IR codes by name, e.g. ultimea.optical
home tv learn <room> <name>                # arms the room's IR unit for 90 s
home tv devices [--discover]               # local device map; --discover refreshes hosts
```

- An `on` or `off` takes 20 to 40 s. Never run two `home tv` actuating commands in parallel.
- A failed step gives `ok: false` and the step's `detail`: report that text.
- `--dry-run` on an actuating command touches nothing. Use it only when Johannes asks for a check.

`home audio` drives Spotify on the devices "Mine" (downstairs) and "Oben" (upstairs), whichever is in use.

```bash
home audio now
home audio play | pause | toggle | next | prev
home audio volume <n|+n|-n>
home audio take [alias]                    # move playback to a room
home audio speaker [alias]
home audio release
```

"Continue the podcast": `home audio play` on the device that last played, or `home audio take <alias>` to move it to a room first. Resuming a named show that is not the current item is not possible through `home audio` yet; say so.

## Rules

- **Do what was asked, nothing more.** A light or scene request is executed
  directly and reported in one line ("Chill an — Wohnzimmer"). Deleting
  scenes, removing accessories, editing or disabling automations: only on an
  explicit request, `--dry-run` first.
- **Names repeat across rooms** (`Bett`, `Esstisch`, `Küche`,
  `Schreibtisch`). Resolve with `home device-map`; if two match and the room
  is unclear, ask once.
- `live refresh failed` → retry the read with `--no-refresh` (last-known).
- `home: HomeClaw unreachable` → the HomeClaw app is not running on the
  mini. Report it; Johannes restarts it. Do not retry-loop.
- "What's broken?" → `home doctor`, then one line per accessory: room, name,
  brand, likely cause (Wi-Fi brand after the router swap: re-provision on
  2.4 GHz; Eve/Thread: power-cycle; via Hue Bridge: fix in the Hue app).
