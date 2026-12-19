# Deploy CricPulse for free (Render)

One free Render service runs the realtime backend **and** serves the overlay +
public scorecard pages. Everything is prepared — you just push the code and click deploy.

## What you get
- Backend + WebSocket at `https://<your-app>.onrender.com`
- Overlay for OBS: `https://<your-app>.onrender.com/overlay.html?token=<overlayToken>`
- Public scorecard: `https://<your-app>.onrender.com/scorecard.html?slug=<publicSlug>`

(The app shows the exact token/slug links under the **Share** button while you score.)

---

## Step 1 — Put the code on GitHub
From the project root:
```bash
git init
git add .
git commit -m "CricPulse MVP"
# create an empty repo on github.com first, then:
git remote add origin https://github.com/<you>/cricpulse.git
git branch -M main
git push -u origin main
```

## Step 2 — Deploy on Render (free)
1. Sign up at https://render.com (free; GitHub login is easiest).
2. **New → Blueprint** → pick your `cricpulse` repo → **Apply**.
   Render reads `render.yaml`, builds the `Dockerfile`, and starts the service on the
   **free** plan.
3. Wait for the first build (a few minutes). You'll get a URL like
   `https://cricpulse.onrender.com`.
4. Open `https://cricpulse.onrender.com/health` → should show `{"ok":true}`.

## Step 3 — Point the app at it
Run the Flutter app against your live backend:
```bash
cd app
flutter run --dart-define=CRIC_API=https://cricpulse.onrender.com
```
Now when you start a match and tap **Share**, you get the real OBS overlay URL and the
public scorecard link, both live.

## Step 4 — Use it live
1. In OBS: **Sources → + → Browser**, paste the overlay URL, size **1920×1080**.
2. Share the scorecard link with viewers.
3. Score in the app — the overlay and scorecard update in real time.

---

## Free-tier caveats (fine for testing, plan around them)
- **Sleeps when idle:** the free service spins down after ~15 min of no traffic. The
  first request then takes ~30–60s to wake. **Before a match, open the `/health` URL
  once** so it's awake when you go live.
- **In-memory storage:** a restart or redeploy clears live matches. Good enough for the
  MVP; move to a database (Postgres) before real tournaments. The `store.ts` interface
  is ready to swap.
- **One build at a time**, limited monthly hours on free — fine for testing.

## Alternatives
- **Railway / Fly.io:** no sleep; Railway uses trial credit, Fly has a small always-on
  allowance. Same Dockerfile works.
- **Static pages on Vercel (optional):** you can also host `overlay.html` + `scorecard.html`
  on Vercel and point them at the backend with `?api=wss://cricpulse.onrender.com&token=...`,
  but the single-service setup above already serves them, so it's not needed.
