# Infrastructure Status

Monitor service uptime through UptimeKuma.

**Base URL:** `https://argo.jkrumm.com/api`
**Auth:** `Authorization: Bearer $HOMELAB_API_KEY`

Argo serves no container data. Container state and logs on homelab and VPS come from the `homelab-ops` skill (`hermes-ops.sh containers|logs <host>`, over SSH).

---

## Quick Commands

```bash
# Any services down? Leaf monitors only: groups cascade from their children
curl -s -H "Authorization: Bearer $HOMELAB_API_KEY" "https://argo.jkrumm.com/api/uptime-kuma/monitors" \
  | jq '{status, lastError, up: [.monitors[] | select(.type != "group" and .status == 1)] | length, total: [.monitors[] | select(.type != "group")] | length, down: [.monitors[] | select(.type != "group" and .status == 0) | .name]}'

# All monitor details (only if asked for specifics)
curl -s -H "Authorization: Bearer $HOMELAB_API_KEY" "https://argo.jkrumm.com/api/uptime-kuma/monitors"
```

---

## Decision Tree

**"Is everything running?" / "Any issues?" / "Is X down?"**
→ Call `/uptime-kuma/monitors` with the jq filter above; show per-monitor detail only if something is down or details are requested

**"Any alerts?" / "What happened?" / "Recent warnings?"**
→ Call `/uptime-kuma/monitors` for current state, plus `skill_view('fleet')` (`factory read health` + `needs`) for the factory's view. Past Kuma/HyperDX alert messages go to the ntfy topic `alerts` and are not readable by Hermes yet (software-factory Issue 259); use the `hyperdx` skill for traces/logs.

**Containers, container logs, "why is X broken?"**
→ `skill_view('homelab-ops')`

---

## Field Semantics

The response is enveloped:

```json
{ "status": "ready", "lastUpdatedAt": "...", "staleSince": null, "lastError": null, "monitors": [...] }
```

| Envelope field | Meaning |
|-|-|
| `status` | `"ready"` live / `"warming"` no data yet / `"stale"` last-known data, connection lost |
| `lastUpdatedAt` | When the bridge last refreshed from UptimeKuma |
| `staleSince` | Non-null = bridge hasn't updated since this timestamp — trust signal is shaky |
| `lastError` | Non-null = bridge errored last poll — surface it if asked "is monitoring working?" |

Per-monitor fields (inside `monitors[]`):

| Field | Values | Meaning |
|-|-|-|
| `status` | `1` | UP — healthy |
| `status` | `0` | DOWN — alert |
| `status` | `2` | PENDING — checking |
| `status` | `3` | MAINTENANCE — expected downtime |
| `uptime1d` | 0.0–1.0 | 24h uptime ratio (0.99 = 99%) |
| `uptime30d` | 0.0–1.0 | 30-day uptime ratio |

---

## Response Formatting

- **All clear:** One line — "All X monitors up."
- **Issues found:** Lead with what's down, then context (uptime ratio, the monitor's `msg`)
