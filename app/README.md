# CricPulse app (Flutter) — Steps 2 & 3

Mobile app shell (auth, navigation, local storage, engine wiring) and the match-setup
flow, plus a **basic working scoring screen** that proves the engine end-to-end.

> ⚠️ This Flutter code was written without a Flutter SDK in the build environment, so it
> has **not been compiled or run here**. Run it on your machine; if `flutter analyze`
> reports anything, paste it back and we'll fix it together. The **scoring engine**
> (`lib/engine/`) is independently verified by its own test suite (below).

## What's included
- **Step 2 — app shell**
  - `main.dart`, `app.dart` — Material 3 theme, `go_router` with an auth redirect.
  - `features/auth/` — local sign-in stub (email + name, "Continue with Google" stub).
    Real backend auth comes in Step 6; **no passwords are stored on device**.
  - `data/` — `Team`/`Player` models + `TeamRepository` (shared_preferences JSON).
  - `engine/` — the scoring engine ported to Dart (mirrors the TypeScript reference).
- **Step 3 — match setup** (`features/match_setup/`)
  - Pick two teams → overs → toss (winner + bat/bowl) → openers + opening bowler →
    **Start scoring**. Batting/bowling sides are derived from the toss.
- **Bridge into Step 4** (`features/scoring/`)
  - A basic scoring screen wired to the engine: run buttons, Wd/Nb/B/Lb, OUT (with
    wicket-type + new-batter pickers), new-over bowler picker, undo, live scorecard.
    The polished one-handed pad is Step 4.

## Run it
This folder has `lib/`, `test/` and `pubspec.yaml` but no platform scaffolding
(android/ios). Generate it first — `flutter create .` adds the missing platform
folders without touching your `lib/`:
```bash
cd app
flutter create . --platforms=android,ios   # generates android/ & ios/ only
flutter pub get
flutter test test/engine_test.dart          # verify the scoring engine (pure Dart)
flutter run                                  # launch on a device/emulator
```

## Try the flow
1. Sign in (any name + email).
2. Teams & players → add 2 teams, 2+ players each.
3. Home → Start a match → pick teams, overs, toss, openers → Start scoring.
4. Tap runs / Wd / Nb / OUT / Undo and watch the scorecard update.

## Known version-sensitivity
- `DropdownButtonFormField` uses `value:`. On very new Flutter this may show a
  deprecation hint suggesting `initialValue:` — swap if `flutter analyze` asks.
- Dart records (`(String, String)`) and switch expressions need Dart ≥ 3.4.

## Step 7 — live sync to the backend
The scoring screen mirrors every delivery/undo to the backend over WebSocket, which
drives the live overlay and public scorecard. It's **best-effort**: the app scores
locally with its Dart engine (offline-first), queues while disconnected, and flushes in
order on reconnect — a dropped network never blocks scoring.

- `data/backend_config.dart` — backend URL (defaults to the Android emulator alias
  `10.0.2.2:8787`). Override: `flutter run --dart-define=CRIC_API=https://api.you.com`
  and optionally `--dart-define=CRIC_OVERLAY=...overlay.html --dart-define=CRIC_SCORECARD=...scorecard.html`.
- `data/api_client.dart` — login + create match. `data/live_sync.dart` — the WS mirror.
- In the scoring screen: a LIVE/SYNC/OFF chip, and a share button with the overlay
  (OBS) URL and the public scorecard link.

The wire protocol (JSON shapes in `data/engine_json.dart`) is **verified against the
real backend** — overlay and scorecard receive live, in-sync state including wickets,
new bowlers and undo. Only the Flutter UI around it is untested here.

## Architecture notes
- The engine is pure and offline-first; UI holds an `InningsState` and replaces it on
  each `scoreBall`/`undo`. Persisting the match event-log to SQLite is a later hardening
  step; live broadcast (Step 7) is wired.
