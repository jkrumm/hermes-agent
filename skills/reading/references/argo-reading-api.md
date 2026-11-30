# Argo Reading API

Bearer auth for every call: `Authorization: Bearer $HOMELAB_API_KEY` (already in env — do NOT run `op`).

## GET /api/reading — shelf (step 1)

```bash
# Hardcover shelf via Argo (Bearer already in env — do NOT run `op`)
curl -s -H "Authorization: Bearer $HOMELAB_API_KEY" \
  https://argo.jkrumm.com/api/reading | python3 -m json.tool
```

Response shape:
```jsonc
{
  "summary": { "total","wantToRead","currentlyReading","read","paused",
               "dnf","ratedCount","avgRating" },
  "shelf": [ {
      "hardcoverBookId",          // stable Hardcover id — use for dedup / linking
      "title","subtitle","slug",  // slug → hardcover.app/books/<slug>
      "authors":[],"genres":[],
      "pages","releaseYear","coverUrl",
      "communityRating","ratingsCount",
      "statusId",   // 1=Want to Read 2=Currently Reading 3=Read 4=Paused 5=DNF
      "status","rating","hasReview",
      "startedDate","readDate","lastReadDate","dateAdded",
      "stats": null // reading time/pace telemetry, populated only once matched
  } ]
}
```

> **Stale shelf?** The shelf is cached from Hardcover. If Johannes just rated or
> shelved something and it's missing, trigger a one-shot resync before reading:
> `curl -s -X POST -H "Authorization: Bearer $HOMELAB_API_KEY" https://argo.jkrumm.com/api/reading/sync`,
> then re-`GET /api/reading`. Don't do this on every run — only when freshness matters.

## Want to Read (step 5)

- **Marking a pick Want to Read on Hardcover** is Johannes's own tap: no API route writes
  to the shelf. Name the pick so he can add it; a book he adds shows up after a resync.
