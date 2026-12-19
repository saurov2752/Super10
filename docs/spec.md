# Cricket Scoring & Broadcast App — Product Specification

> A build spec for a cricket scoring, tournament management, and live-stream overlay platform.
> Modeled on the category (CricPulse-style products) but written as a clean-room spec for your own app:
> features, data model, scoring logic, user flows, and architecture. No proprietary code or assets are reproduced here —
> everything below is derived from publicly observable features plus general cricket-scoring domain knowledge.

Last updated: 2026-12-19

---

## 1. Product Vision

A single platform that lets a non-broadcaster run a **professional-looking live cricket stream** from a phone. Three pillars:

1. **Scoring** — fast, offline-capable ball-by-ball scoring on a mobile app.
2. **Broadcast overlays** — TV-style graphics (score bar, batsman cards, wickets, etc.) that update in real time over a browser source in OBS / vMix / PRISM / Streamlabs.
3. **Tournaments & stats** — fixtures, points tables (with NRR), player career stats, and auto-generated social graphics.

**Core value proposition:** turn a ৳0 phone-scored match into a YouTube/Facebook broadcast that looks like a TV production, without a graphics operator.

**Primary market (observed):** local/club/league cricket in South Asia (Bangladesh-first: bKash payments, BDT pricing), streamers and tournament organizers. Android-first; no iOS in the reference product.

---

## 2. Users & Personas

| Persona | Needs | Key surfaces |
|---|---|---|
| **Scorer** | Enter every ball quickly, fix mistakes, works even with bad network at the ground | Mobile app — scoring screen |
| **Tournament organizer** | Create teams/players, schedule fixtures, auto points table, public page | Mobile app + web dashboard |
| **Broadcaster / streamer** | Copy a browser-source URL, pick a theme, go live | Web dashboard + OBS/vMix |
| **Viewer / fan** | Watch the stream; follow a public scorecard link | Public scorecard page (web) |
| **Commentator (optional)** | Second person controlling overlay toggles while scorer scores | Mobile remote / dashboard |

Roles map to permissions (see §9 Auth & Roles).

---

## 3. Platform & Recommended Stack

This is a recommendation, not a copy of the reference product's internals (which are not public).

- **Mobile app:** Android-first. Flutter or React Native for cross-platform later (iOS). Offline-first local DB.
- **Local storage / offline:** SQLite (via Drift/Room) or WatermelonDB. Every ball is written locally first.
- **Sync & realtime:** WebSocket gateway (authoritative server). On reconnect, push a queued log of events.
- **Backend:** Node.js/NestJS or Go. REST for CRUD, WebSocket channel per match for live push.
- **Database:** PostgreSQL (relational data fits cricket well). Redis for live match state + pub/sub fan-out to overlays.
- **Overlay renderer:** A web app (React) served per-match at a unique Browser Source URL, subscribing to the match WebSocket; rendered at 1920×1080, transparent background.
- **Web dashboard:** React/Next.js at `app.yourdomain`. Google sign-in + email.
- **Media/graphics:** Server-side image generation (e.g., `@napi-rs/canvas`, Puppeteer, or Satori) for posters; client canvas acceptable for MVP.
- **Payments:** bKash/Nagad (manual TrxID + webhook later) and card (Stripe or local gateway) — see §12.

---

## 4. System Architecture

```
┌─────────────┐     writes ball events      ┌──────────────────┐
│  Mobile App │ ───────────────────────────▶ │   API + WS Gateway │
│  (Scorer)   │ ◀─── sync / ack / state ──── │   (authoritative)  │
└─────────────┘                              └────────┬───────────┘
      │ offline queue                                 │ pub/sub (Redis)
      ▼                                                ▼
 local SQLite                          ┌───────────────┴───────────────┐
                                        ▼                               ▼
                               ┌─────────────────┐            ┌──────────────────┐
                               │ Overlay Renderer │            │  Public Scorecard │
                               │ (Browser Source) │            │   + Tournament    │
                               │  in OBS/vMix     │            │   pages (web)     │
                               └─────────────────┘            └──────────────────┘
```

- **Single source of truth:** the server's match state, rebuilt from the ordered ball-event log (event sourcing works very well here — every ball is an immutable event; current score is a fold over events; undo = drop last event and re-fold).
- **Overlay is read-only:** subscribes to match channel, never writes.
- **Offline:** scorer app keeps scoring from local state; buffered events flush on reconnect in order.

---

## 5. Feature Inventory

### 5.1 MVP (Phase 1)
- Create a match (teams, players, overs, toss).
- Ball-by-ball scoring: runs 0–6, wides, no-balls, byes, leg-byes, wickets, overthrows.
- Undo / edit last ball.
- Live scorecard (batting, bowling, extras, fall of wickets).
- One overlay theme + unique Browser Source URL, live-updating.
- Public shareable scorecard link.
- Email + Google auth.

### 5.2 Phase 2
- Multiple overlay themes (start with 3–5, scale toward the "22+" marketing count).
- Tournament manager: teams, squads, fixtures, points table with **NRR**.
- Player career stats (batting avg, SR, bowling econ, match history).
- DLS calculator (rain-affected targets).
- Auto social graphics: result poster, Playing XI, Man of the Match.
- Mobile "remote" + separate overlay controller (toggle cards on/off).
- Paid passes / monetization.

### 5.3 Phase 3
- Multi-scorer / co-scoring on one match.
- Sponsor banners + custom team logos on overlays.
- Commentary text feed to overlay.
- Analytics (wagon wheel, Manhattan, partnership charts).
- iOS app, public API, embeddable widgets.

---

## 6. Data Model

Core entities (event-sourced balls at the center):

```
User (id, name, email, auth_provider, role)
Team (id, name, short_name, logo_url, owner_user_id)
Player (id, team_id, name, photo_url, batting_style, bowling_style, role)
Tournament (id, name, format, owner_user_id, public_slug, start_date, end_date)
TournamentTeam (tournament_id, team_id)
Match (id, tournament_id?, team_a_id, team_b_id, overs_limit, ball_type, venue,
       status[upcoming|live|completed|abandoned], toss_winner_id, toss_decision,
       public_slug, overlay_token, theme_id)
Innings (id, match_id, batting_team_id, bowling_team_id, number[1|2],
         target?, dls_target?, total_runs, wickets, overs_completed, extras_json)
BallEvent (id, innings_id, over_number, ball_in_over, striker_id, non_striker_id,
           bowler_id, runs_off_bat, extra_type[none|wide|noball|bye|legbye],
           extra_runs, wicket_json?, is_legal_delivery, sequence_no, created_at)
Wicket (embedded in BallEvent: type[bowled|caught|lbw|runout|stumped|hitwicket|...],
        out_player_id, fielder_id?, bowler_credit_bool)
BatsmanInnings (derived: innings_id, player_id, runs, balls, 4s, 6s, how_out, strike_rate)
BowlerInnings (derived: innings_id, player_id, overs, maidens, runs, wickets, economy)
PointsRow (derived: tournament_id, team_id, played, won, lost, tied, nr, points, nrr)
Pass / Subscription (id, user_id, plan, starts_at, ends_at, status, payment_ref)
```

**Derived tables** (BatsmanInnings, BowlerInnings, PointsRow) are projections — compute from BallEvents so they can always be rebuilt and never drift.

---

## 7. Scoring Engine — The Core Logic

This is the hardest and most important part. Get this exactly right; it is where competing apps win or lose trust.

### 7.1 Delivery outcomes
Each ball records: `runs_off_bat`, `extra_type`, `extra_runs`, optional `wicket`, and whether it's a **legal delivery** (counts toward the over).

| Outcome | Legal ball? | Runs added | Strike rotates? | To bat/bowl stat |
|---|---|---|---|---|
| Dot | Yes | 0 | No | Ball to batter & bowler |
| 1/2/3/4/6 off bat | Yes | runs | On odd runs | Runs to batter; conceded by bowler |
| Wide | **No** | 1 + extra runs run | Only if batters cross on it | Extras; to bowler (conceded) |
| No-ball | **No** | 1 + runs off bat/ byes | Per runs | Penalty = extras; off-bat runs to batter; free hit next |
| Bye | Yes | extra runs | On odd | Extras; ball to bowler but not runs conceded (byes/leg-byes don't count against bowler) |
| Leg-bye | Yes | extra runs | On odd | Extras; ball counts, runs not charged to bowler |

**Edge cases to implement explicitly (these are where bugs live):**
- **Overthrows:** add to off-bat or extras depending on original ball; batters keep running.
- **Wide + byes:** extra runs beyond the 1-run wide penalty are still "wides" in many scoring conventions — make the convention configurable or follow MCC laws.
- **No-ball + run out** possible; no-ball + bowled is not out.
- **Free hit:** after a no-ball (in limited overs), next legal delivery is a free hit — batter can only be out run-out (and a few other modes). Flag it.
- **Strike rotation at end of over:** swap striker/non-striker.
- **Last-ball logic:** over completes only after 6 **legal** deliveries.
- **Retired hurt / retired out**, **run out on which end**, **which batter faced** when runs + wicket on same ball.
- **Innings end conditions:** all out (wickets = players−1), overs exhausted, or target chased.

### 7.2 Undo / Edit
- Event-sourced: **undo = remove last BallEvent and re-fold** the innings. Deterministic, no partial-state corruption.
- Edit a past ball: allow correcting the last N balls; re-fold from that point. Warn if it changes over/strike/wicket downstream.

### 7.3 Net Run Rate (NRR)
```
NRR = (total runs scored / total overs faced) − (total runs conceded / total overs bowled)
```
- A team **all out** before using all overs is treated as having faced the **full quota** of overs for NRR.
- Track per-tournament aggregates across all matches.

### 7.4 DLS (Duckworth-Lewis-Stern)
- Rain-affected targets. The professional DLS tables/algorithm are proprietary (ICC Standard Edition).
- For MVP, offer a **simplified par-score / revised-target calculator** and clearly label it as an approximation, OR license/implement the published DLS Standard Edition resource tables.
- Inputs: overs lost, wickets down, score at interruption, team-1 total. Output: revised target / par score.
- **Legal note:** validate your DLS implementation against official examples; don't claim "official DLS" unless it matches.

---

## 8. App Information Architecture (Screens)

### Mobile app
```
Auth (login / signup / Google)
Home / Dashboard
 ├─ My Matches (live, upcoming, completed)
 ├─ Quick Score (start a match fast)
 ├─ Teams & Players (CRUD, photos)
 ├─ Tournaments
 │   ├─ Tournament detail (fixtures, points table, stats)
 │   └─ Create/edit tournament
 ├─ Overlays (pick theme, copy Browser Source URL, QR)
 ├─ Posters / Graphics generator
 └─ Settings (account, passes/billing, DLS, help)

Match Setup flow → Scoring Screen → Match Summary
```

### Scoring screen layout (the money screen)
- Top: compact live score (team, R/W, overs, CRR, target/RRR).
- Middle: current batters (striker ●), bowler, this-over ball track (• 1 4 W wd …).
- Primary input pad: 0 1 2 3 4 6, plus **Wide / No-ball / Bye / Leg-bye / Wicket** modifiers and **Undo**.
- Secondary: overthrow, retire, change bowler/batter, end over confirm.
- Design for **one-handed, fast taps**; big targets; haptic feedback; confirm only destructive actions.

### Web dashboard
```
Login → Matches list → Match control
 ├─ Browser Source URL + theme picker + preview
 ├─ Overlay toggles (show/hide score bar, batsman card, bowler card, etc.)
 ├─ Tournament management (fixtures, points, public page)
 └─ Billing / passes
Public: /match/:slug (scorecard), /t/:slug (tournament page), /overlay/:token (renderer)
```

---

## 9. Auth & Roles

- **Auth:** Email/password + Google OAuth (Google sign-in is present in the reference product).
- **Roles:** Owner (creator of a team/tournament/match), Scorer, Broadcaster, Viewer (public, no auth).
- **Match tokens:** overlay URL carries an unguessable token (not the match id) so the browser source works without login but can't be enumerated. Put tokens in path, never in query strings with PII.
- **Multi-scorer (Phase 3):** invite a second user to a match with scorer permission; server resolves conflicts by sequence number (last-writer or lock the "live" ball).

---

## 10. Overlay / Broadcast System

**Flow:** score on phone → server broadcasts state → overlay web page (opened as a Browser Source in OBS/vMix/PRISM/Streamlabs at 1920×1080, transparent) renders animated graphics → streamer sends to YouTube/Facebook/Twitch/RTMP.

Design requirements:
- **Transparent background**, exact 1920×1080, crisp at broadcast scale.
- **Low latency:** WebSocket push, target sub-second from tap to overlay.
- **Animated transitions** (score bar slide-in, boundary/wicket stingers).
- **Themeable:** a theme = a set of layouts + colors + fonts + optional sponsor slots. Store theme as config (JSON) + assets, not hard-coded, so adding themes is cheap (helps reach the "22+ themes" goal).
- **Controllable:** dashboard toggles which widgets are visible (full scorecard vs minimal bar vs batsman comparison).
- **Custom branding:** team logos + sponsor banners uploadable.
- **Resilience:** overlay must reconnect silently and re-fetch current state; never show a broken/empty bar on the broadcast.

Overlay widget set (typical): score bar, this-over tracker, striker/non-striker card, bowler figures, last-wicket, partnership, target/RRR, Playing XI lower-third, result card, Man of the Match.

---

## 11. Tournament Management

- Create tournament: name, format (league / knockout / groups+knockout), team list.
- Squads per team; fixtures (auto round-robin generator or manual).
- Auto **points table**: P, W, L, T, NR, Points, **NRR** — computed from completed matches.
- Player leaderboards: most runs, most wickets, best SR/economy.
- **Public tournament page** (`/t/:slug`): fixtures, live links, points table, stats — shareable, no login.

---

## 12. Monetization (reference pricing for sizing)

Observed reference tiers (BDT) — use as a market benchmark, set your own:

| Plan | Price | Scope |
|---|---|---|
| 1 Match Pass | ৳120 (~$0.99) | one match, both innings |
| 7 Days Broadcast | ৳1,150 | unlimited matches, 7 days |
| 30 Days Pro Scorer | ৳2,350 | unlimited matches, 30 days |
| 365 Days Broadcaster | ৳17,500 | unlimited matches, 365 days (~35% saving) |

- **Free tier:** basic scoring + public scorecard + standard scoreboard (acquisition funnel).
- **Paid unlocks:** premium broadcast overlay themes, HD overlays, custom logos/sponsor banners, DLS, (and multi-scorer — gate this on the top plan).
- **Payments:** bKash / Nagad / Rocket (mobile money, big in BD) + Visa/Mastercard/AMEX for international.
- **Activation:** reference product uses **manual bKash TrxID entry → activation in 1–5 min**. Improve this with a payment webhook / auto-verification to remove the manual step (a real pain/scale risk).
- **Must-have that the reference lacks:** a real **Refund Policy** and **Terms of Use** (the reference links both to the privacy URL — a gap to avoid).

---

## 13. Non-Functional Requirements

- **Offline-first:** scoring must fully work with no network; sync on reconnect, in order, idempotently (sequence numbers prevent double-apply).
- **Data integrity:** event log is append-only + signed sequence; derived stats recomputed, never hand-edited.
- **Latency:** tap-to-overlay < 1s on decent network.
- **Privacy/compliance:** publish a real privacy policy, terms, refund policy. Data-safety: collect only what's needed (name, email, photos for players, device IDs); encrypt in transit; support account + data deletion. (The reference app's privacy link does not resolve to an actual policy — don't repeat that.)
- **Accessibility:** large tap targets, high-contrast scoring UI usable in sunlight.
- **Localization:** English + Bengali at minimum.

---

## 14. Suggested Build Roadmap

1. **Milestone 1 — Scoring core:** event-sourced engine (§7) + local offline + live scorecard. No overlays yet. This is the foundation; ship it correct.
2. **Milestone 2 — Realtime + one overlay:** WS gateway, one themeable overlay, Browser Source URL, public scorecard.
3. **Milestone 3 — Tournaments + stats + NRR.**
4. **Milestone 4 — Monetization + more themes + posters.**
5. **Milestone 5 — DLS, multi-scorer, iOS, analytics.**

---

## 15. Open Questions (decide before building)

- Scoring convention: follow strict MCC Laws, or the local league conventions your users expect (esp. wides+byes, free-hit dismissals)? Make configurable.
- DLS: license/implement official tables, or ship a clearly-labeled approximation?
- Overlay rendering: pure web (easiest, browser-source friendly) vs native — web is the right call for OBS/vMix compatibility.
- Payments: invest early in auto-verification, or launch with manual TrxID like the reference?
- Themes: build a theme-config format from day one so new themes are data, not code.

---

## 16. Sources & Method

Built from public sources only — the Google Play listing, the cricpulse.live site (home + pricing), and general cricket-scoring domain knowledge. No APK was decompiled and no proprietary code or assets were used. Treat reference pricing/feature details as market benchmarks, not copied material. Verify DLS and scoring conventions against official sources (ICC/MCC Laws) during implementation.

Sources:
- Google Play listing: https://play.google.com/store/apps/details?id=com.cricpulse.live
- CricPulse website: https://cricpulse.live/ and /pricing
