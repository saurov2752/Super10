# @cricpulse/overlay — Steps 8 & 9 (broadcast + public web views)

Two read-only web views driven by the backend's WebSocket feed:
- **Step 8 — `overlay.html`**: TV-style broadcast overlay for OBS / vMix / PRISM /
  Streamlabs. Transparent 1920×1080 lower-third: score, overs, both batsmen, bowler
  figures, this-over balls, CRR / chase, FREE HIT badge, FOUR / SIX / WICKET flashes.
- **Step 9 — `scorecard.html`**: public, mobile-first live scorecard for fans — hero
  score, full batting + bowling tables, extras, fall of wickets, this-over strip, a live
  indicator. Shareable by link (served at `/match/:slug` in production).

## Files
- `overlay.html`, `scorecard.html` — the two pages (load `render.js` + `demo-states.js`).
- `render.js` — **pure** formatters: `formatScore` (overlay) and `formatFullCard`
  (scorecard). `InningsState → display values`. No DOM, fully testable.
- `demo-states.js` — real engine snapshots for demo mode.
- `test/render.test.mjs`, `test/scorecard.test.mjs` — verify both formatters against
  states from the real engine (9 tests).

## Use it as a browser source
Point OBS/vMix at the page as a **Browser Source**, size **1920×1080**:

- **Live:** `overlay.html?api=ws://YOUR_BACKEND:8787&token=<overlayToken>`
  (or `&slug=<publicSlug>`). The `overlayToken` comes from `POST /matches`.
- **Demo (no backend):** `overlay.html?demo=1` — self-animates so you can position and
  theme it before a match.

The public scorecard works the same way: `scorecard.html?api=ws://host:8787&slug=<publicSlug>`
for live, or `scorecard.html?demo=1` to preview.

The background is transparent, so it composites over your camera/video. Set the
browser source to 1920×1080 and the page fills it.

## How it stays in sync
On connect the backend sends the current state; thereafter every ball/undo broadcasts a
new `InningsState`, which `formatScore()` turns into the bar. The socket auto-reconnects
and re-fetches current state, so a dropped connection never leaves a broken bar on air.

## Verified here
- `npm test` → formatter checks pass against **real engine** states (score, overs, CRR,
  this-over reset, free hit, required run rate).
- Rendered in the artifact viewer: the lower-third draws correctly with a transparent
  background.

## Theming
A theme is just CSS (`:root` accent colors + layout). Duplicate the block and switch via
a `?theme=` param to grow toward multiple broadcast themes — no logic changes needed.
