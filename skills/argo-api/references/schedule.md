# Schedule (Google Calendar)

Check upcoming events across all personal calendars. Mail is not readable: say so.

**Base URL:** `https://argo.jkrumm.com/api`
**Auth:** `Authorization: Bearer $HOMELAB_API_KEY`

---

## Quick Commands

```bash
# Upcoming calendar events (default 30 days)
curl -s -H "Authorization: Bearer $HOMELAB_API_KEY" "https://argo.jkrumm.com/api/calendar"

# Shorter window
curl -s -H "Authorization: Bearer $HOMELAB_API_KEY" "https://argo.jkrumm.com/api/calendar?days=7"
```

---

## Decision Tree

**"What's on my calendar?" / "Any meetings today?"**
→ Call `/calendar?days=7` — filter results to today/this week in your response
→ Events include `start`, `end`, `isAllDay`, `location`, `videoLink`, `attendees`

**"What's my schedule this week?"**
→ Combine `/calendar?days=7` with tasks from the tasks reference for a full picture

---

## Field Semantics

### Calendar Events
| Field | Notes |
|-|-|
| `start` / `end` | ISO timestamp, or `YYYY-MM-DD` for all-day events |
| `isAllDay` | `true` = no specific time |
| `attendees` | Array with `status`: `accepted`, `declined`, `tentative`, `needsAction` |
| `videoLink` | Google Meet or conference link (nullable) |
| `calendarName` | Which calendar the event belongs to |

---

## Response Formatting

- **Today's schedule:** List events chronologically with time, title, and location/video link. Flag conflicts.
- **Don't dump raw attendee lists** unless asked — just mention count ("3 attendees, all accepted")
- **All-day events:** Show as "All day" not a time range
- **Calendar + tasks combo:** When asked about "my day" or "schedule", consider combining calendar events with due tasks for a complete picture