# @cricpulse/backend — Step 6

REST + WebSocket backend. **Authoritative scoring:** the server folds ball events with
the *same* `@cricpulse/scoring-engine` the app uses, so client and server can never
drift. MVP storage is in-memory (swap for Postgres later; the `store.ts` interface stays).

## Run
```bash
cd packages/backend
npm install
npm start        # http://localhost:8787  (ws: /ws)
npm test         # end-to-end integration test (boots server, scores, checks fan-out)
```

## REST
| Method | Path | Auth | Purpose |
|---|---|---|---|
| POST | `/auth/login` | — | `{email,name}` → `{token}` (MVP stub) |
| POST | `/matches` | Bearer | `{config, opening}` → `{matchId, overlayToken, publicSlug}` |
| GET | `/matches/:id` | Bearer | full match view |
| GET | `/overlay/:token` | — | `{state}` for the overlay (read-only) |
| GET | `/public/:slug` | — | `{state}` for the public scorecard (read-only) |
| GET | `/health` | — | liveness |

## WebSocket `/ws`
Connect with query params:
- **Scorer:** `/ws?role=scorer&matchId=<id>&auth=<token>`
- **Viewer/overlay:** `/ws?role=viewer&token=<overlayToken>` (or `&slug=<publicSlug>`)

On connect the server sends the current `{type:'state', state}`. Scorer → server:
```json
{ "type": "ball", "delivery": { "outcome": "runs", "runs": 4 } }
{ "type": "undo" }
```
Server → all subscribers of that match: `{ "type":"state", "state": <InningsState> }`.
Invalid deliveries return `{ "type":"error", "error": "..." }` to the scorer only.
Viewers are strictly read-only (their inbound messages are ignored).

## Verified here
`npm test` passes: login → create match → scorer scores 4 then 6 → **viewer receives
live state** → undo reflected live → invalid ball rejected → public scorecard REST matches.
`tsc --strict` is clean.

## Not yet (next steps)
- Persistence (Postgres) + restart durability + offline event replay from the app (Step 7).
- Overlay renderer page that consumes `/ws?role=viewer&token=...` (Step 8).
- Public scorecard web page (Step 9).
- Real auth (replace the token stub), rate limiting, and deploy config.
