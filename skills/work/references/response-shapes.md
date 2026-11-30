# Response shapes (key fields by endpoint)

Authoritative field reference for the work calendar and the curated alerts feed. Use as a contract — if Argo's response is missing one of these, surface the gap explicitly rather than hallucinating a default.

## `/m365/calendar/upcoming` — **bare array, no wrapper**

`start`/`end` are UTC — see `gotchas.md` before narrating a time.

```ts
Array<{
  id: string,
  title: string,
  start: string,                           // ISO 8601 UTC, or "YYYY-MM-DD" for isAllDay
  end:   string,
  isAllDay: boolean,
  isOnlineMeeting: boolean,
  location?: string,
  organizer?: { name: string, email: string },
  attendees: Array<{ name, email, status }>,
  bodyPreview?: string,
  videoLink?: string,                      // Teams joinUrl
  webLink?: string                         // Outlook web URL
}>
```

## `/m365/important` (curated alerts feed)

```ts
{ messages: Array<{
    source: "chat" | "channel",
    sourceId: string,                      // composite: "chat:<id>" or "channel:<team>:<channel>"
    label: string,                         // user tag
    displayName: string | null,
    notes: string | null,
    message: ChatMessage                   // see /m365/chats/:id/messages for shape
}> }
```
