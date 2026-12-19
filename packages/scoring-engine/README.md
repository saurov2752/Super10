# @cricpulse/scoring-engine

Event-sourced cricket scoring engine. Pure logic, no I/O — runs on-device (offline)
and on the server, producing identical results. This is **Step 1** of the MVP build.

## Why event-sourced?

An innings is an ordered list of `Delivery` events. All derived state (score, batter
cards, bowler figures, extras, fall of wickets) is a **fold** over that list:

```
state = reduce(deliveries)
undo  = drop last delivery, re-fold   // deterministic, never corrupts state
edit  = replace a delivery, re-fold
```

This is why `undo` is trivially correct and why the server can rebuild a match from
its log at any time.

## API

```ts
import { startInnings, scoreBall, undo, runRate, requiredRunRate } from './src/index.ts';

let s = startInnings(config, { strikerId, nonStrikerId, bowlerId });
const r = scoreBall(s, { outcome: 'runs', runs: 4 });
if (r.ok) s = r.state; else console.log(r.error);
s = undo(s).state;
```

### Delivery input
| outcome | `runs` means | legal ball? |
|---|---|---|
| `runs` | runs off the bat (0–6) | yes |
| `bye` | byes run | yes |
| `legbye` | leg-byes run | yes |
| `wide` | total wide runs incl. 1 penalty (≥1) | no |
| `noball` | runs off the bat; +1 penalty added automatically | no |

- On a wicket, pass `wicket: { type, who }` and (if the innings continues) `newBatterId`
  on the **same** delivery.
- On the first ball of a new over, pass `bowlerId`.

## Covered rules
- Runs, boundaries (4/6 counted), strike rotation on odd runs.
- Wides & no-balls (illegal balls), byes & leg-byes (not charged to bowler).
- No-ball → free hit on next delivery; free hit allows only run-out; persists through a wide.
- Wickets: bowled, caught, lbw, run-out, stumped, hit-wicket, retired. Run-out/retired
  not credited to the bowler.
- Over completion (6 legal balls), strike swap, new-bowler requirement, maiden detection.
- Innings end: all out, overs complete, target reached.
- Undo / re-fold. Run rate & required run rate.

## Known simplifications (documented TODOs for later)
These are deliberately simplified in the MVP engine and flagged for the full version:
- **Boundary wides** (wide that runs away for 4): rotation is computed from runs *run*,
  which is correct for run-wides but not boundary-wides.
- **Run-out strike resolution**: `crossedBeforeRunout` swaps ends once; the full
  end-of-over + mid-pitch crossing matrix is not exhaustively modelled.
- **Byes off a no-ball** are not separated from off-bat runs.
- **Retired hurt** (can resume) vs **retired out** — only retired-out is modelled.
- Scoring convention is MCC-style; local-league variants should be made configurable.

## Run it
```
npm test        # 22 unit tests (node:test, no deps)
npm run typecheck
npm run demo     # scores a short over and prints a scorecard
```

The test suite doubles as a **language-agnostic conformance spec**: a Dart port for the
Flutter app must pass the same vectors.
