# CricPulse MVP (monorepo)

Cricket scoring, tournaments and broadcast overlays. Build spec in [`docs/spec.md`](docs/spec.md).

## Layout
```
docs/spec.md                     # full product/build spec
packages/scoring-engine/         # Step 1 — event-sourced scoring engine (TypeScript, 22 tests ✅)
packages/backend/                # Step 6 — REST + WebSocket, authoritative scoring (integration test ✅)
packages/overlay/                # Steps 8-9 — broadcast overlay + public scorecard (formatter tests ✅)
app/                             # Steps 2–3 — Flutter app shell, match setup, basic scoring (Dart engine port)
```

## Build progress
| Step | What | Status |
|---|---|---|
| 1 | Scoring engine (core logic) | ✅ built + tested here (TS) |
| 2 | Mobile app shell (auth, nav, storage, engine) | ✅ written (Flutter, run on your machine) |
| 3 | Match setup flow | ✅ written (Flutter) |
| — | Basic scoring screen (bridge to Step 4) | ✅ written (Flutter) |
| 6 | Backend + WebSocket + storage | ✅ built + integration-tested here (TS) |
| 8 | Overlay renderer (browser source) | ✅ built + tested + rendered here |
| 9 | Public scorecard web page | ✅ built + tested + rendered here |
| 7 | App ↔ backend live sync | ✅ written + protocol verified here |
| — | Deploy setup (Render, one service) | ✅ live at cricpulse-hqz0.onrender.com |
| — | APK build (Codemagic CI) | ✅ built + installable |
| 4 | Polished scoring screen | ✅ modifier pad, this-over strip, extras-with-runs |
| 11 | Store assets + closed testing + ship | ⏳ |

## The one-engine design
`packages/scoring-engine` (TypeScript) is the reference. The backend imports it directly,
so the server is authoritative. The Flutter app carries a **Dart port** (`app/lib/engine`)
for offline scoring; both share the same test vectors, so logic can't drift.

## Verified in the build environment
- `packages/scoring-engine`: `npm test` (22/22), `tsc --strict` clean.
- `packages/backend`: `npm test` (end-to-end), `tsc --strict` clean.
- `app/`: Dart written but not compiled here (no Flutter SDK) — run `flutter test` / `flutter run` on your machine.
