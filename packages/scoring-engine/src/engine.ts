// ============================================================================
// Cricket Scoring Engine — core logic
// Pure, event-sourced. No I/O. Safe to run on-device (offline) and on server.
// ============================================================================

import type {
  Delivery,
  InningsConfig,
  InningsOpen,
  InningsState,
  ApplyResult,
  BatterCard,
  BowlerCard,
  Extras,
  FallOfWicket,
  InningsResultKind,
} from './types.ts';

const EMPTY = ''; // sentinel for an empty batting end (awaiting new batter)

function oversStr(legalBalls: number): string {
  return `${Math.floor(legalBalls / 6)}.${legalBalls % 6}`;
}

function nameOf(config: InningsConfig, id: string): string {
  const p =
    config.battingOrder.find((x) => x.id === id) ??
    config.bowlers.find((x) => x.id === id);
  return p ? p.name : id;
}

/** Validate a delivery against the current state before applying. */
export function validate(state: InningsState, d: Delivery): string | null {
  if (state.status !== 'in_progress') return 'innings is already complete';
  const battersInSide = state.config.battingOrder.length;
  const willContinue = state.wickets + 1 < battersInSide - 1;
  if (d.wicket && willContinue && !d.newBatterId)
    return 'a wicket fell and the innings continues: newBatterId is required';
  if (state.needNewBatter && !d.newBatterId)
    return 'a wicket fell: newBatterId is required';
  if (state.needNewBowler && !d.bowlerId)
    return 'over complete: bowlerId is required for the new over';
  if (d.runs < 0 || d.runs > 7) return 'runs out of range';
  if (d.outcome === 'wide' && d.runs < 1) return 'a wide is at least 1 run';

  const w = d.wicket;
  if (w) {
    if (d.outcome === 'wide' && !['runout', 'stumped', 'hitwicket'].includes(w.type))
      return `${w.type} is not possible off a wide`;
    if (d.outcome === 'noball' && w.type !== 'runout')
      return 'only a run-out is possible off a no-ball';
    if (state.freeHit && w.type !== 'runout')
      return 'on a free hit a batter can only be run out';
  }
  return null;
}

/** Fold the full delivery list into derived state. Deterministic. */
function fold(
  config: InningsConfig,
  open: InningsOpen,
  deliveries: Delivery[],
): InningsState {
  let strikerId = open.strikerId;
  let nonStrikerId = open.nonStrikerId;
  let bowlerId = open.bowlerId;

  let totalRuns = 0;
  let wickets = 0;
  let legalBalls = 0;
  let freeHit = false;
  let needNewBowler = false;
  let needNewBatter = false;
  let status: InningsResultKind = 'in_progress';

  const extras: Extras = {
    wides: 0, noballs: 0, byes: 0, legbyes: 0, penalties: 0, total: 0,
  };
  const fow: FallOfWicket[] = [];

  interface BCard { runs: number; balls: number; fours: number; sixes: number; out: boolean; howOut?: string; }
  const bat = new Map<string, BCard>();
  const batOrder: string[] = [];
  function batter(id: string): BCard {
    let c = bat.get(id);
    if (!c) { c = { runs: 0, balls: 0, fours: 0, sixes: 0, out: false }; bat.set(id, c); batOrder.push(id); }
    return c;
  }
  interface WCard { legalBalls: number; maidens: number; runs: number; wickets: number; }
  const bowl = new Map<string, WCard>();
  const bowlOrder: string[] = [];
  function bowlerC(id: string): WCard {
    let c = bowl.get(id);
    if (!c) { c = { legalBalls: 0, maidens: 0, runs: 0, wickets: 0 }; bowl.set(id, c); bowlOrder.push(id); }
    return c;
  }

  batter(strikerId); batter(nonStrikerId); bowlerC(bowlerId);

  let overCharged = 0; // runs charged to current bowler in the current over

  const battersInSide = config.battingOrder.length;

  for (const d of deliveries) {
    // --- apply pending selections carried in this delivery ---
    if (needNewBowler && d.bowlerId) { bowlerId = d.bowlerId; bowlerC(bowlerId); needNewBowler = false; overCharged = 0; }
    if (needNewBatter && d.newBatterId) {
      if (strikerId === EMPTY) strikerId = d.newBatterId;
      else if (nonStrikerId === EMPTY) nonStrikerId = d.newBatterId;
      batter(d.newBatterId);
      needNewBatter = false;
    }

    const thisBallFreeHit: boolean = freeHit;
    const sb = batter(strikerId);
    const bw = bowlerC(bowlerId);

    const legal = d.outcome === 'runs' || d.outcome === 'bye' || d.outcome === 'legbye';
    let runsToTeam = 0;
    let rotate = false;
    let chargedToBowler = 0;

    if (d.outcome === 'runs') {
      runsToTeam = d.runs;
      sb.runs += d.runs; sb.balls += 1;
      if (d.runs === 4) sb.fours += 1;
      if (d.runs === 6) sb.sixes += 1;
      chargedToBowler = d.runs;
      rotate = d.runs % 2 === 1;
    } else if (d.outcome === 'bye') {
      runsToTeam = d.runs; sb.balls += 1;
      extras.byes += d.runs;
      rotate = d.runs % 2 === 1;
    } else if (d.outcome === 'legbye') {
      runsToTeam = d.runs; sb.balls += 1;
      extras.legbyes += d.runs;
      rotate = d.runs % 2 === 1;
    } else if (d.outcome === 'wide') {
      const w = Math.max(1, d.runs);
      runsToTeam = w; extras.wides += w; chargedToBowler = w;
      rotate = (w - 1) % 2 === 1; // runs physically run (minus the 1 penalty)
    } else if (d.outcome === 'noball') {
      const offBat = d.runs;
      runsToTeam = 1 + offBat;
      extras.noballs += 1; // penalty
      sb.runs += offBat; sb.balls += 1;
      if (offBat === 4) sb.fours += 1;
      if (offBat === 6) sb.sixes += 1;
      chargedToBowler = 1 + offBat;
      rotate = offBat % 2 === 1;
    }

    totalRuns += runsToTeam;
    bw.runs += chargedToBowler;
    overCharged += chargedToBowler;

    if (legal) { legalBalls += 1; bw.legalBalls += 1; }

    // running between the wickets rotates strike
    if (rotate) { const t = strikerId; strikerId = nonStrikerId; nonStrikerId = t; }

    // --- wicket ---
    if (d.wicket) {
      const w = d.wicket;
      // run-out crossing: if they crossed on the fatal run, ends swap once more
      if (w.type === 'runout' && w.crossedBeforeRunout) {
        const t = strikerId; strikerId = nonStrikerId; nonStrikerId = t;
      }
      const outId = w.who === 'striker' ? strikerId : nonStrikerId;
      // free hit: dismissal only valid if run-out (already validated)
      const bc = batter(outId);
      bc.out = true;
      bc.howOut = w.type;
      wickets += 1;
      if (w.type !== 'runout' && w.type !== 'retired') bw.wickets += 1;
      fow.push({ wicketNumber: wickets, score: totalRuns, overs: oversStr(legalBalls), batterOutId: outId });
      // empty the dismissed end
      if (w.who === 'striker') strikerId = EMPTY; else nonStrikerId = EMPTY;

      if (wickets >= battersInSide - 1) {
        status = 'all_out';
      } else if (d.newBatterId) {
        // new batter chosen on the same delivery takes the empty end
        if (strikerId === EMPTY) strikerId = d.newBatterId;
        else if (nonStrikerId === EMPTY) nonStrikerId = d.newBatterId;
        batter(d.newBatterId);
      } else {
        needNewBatter = true;
      }
    }

    // --- target reached? ---
    if (status === 'in_progress' && config.target !== undefined && totalRuns >= config.target) {
      status = 'target_reached';
    }

    // --- over completion ---
    if (status === 'in_progress' && legal && legalBalls % 6 === 0) {
      if (overCharged === 0) bw.maidens += 1;
      // swap strike for new over
      const t = strikerId; strikerId = nonStrikerId; nonStrikerId = t;
      needNewBowler = true;
      if (legalBalls >= config.maxOvers * 6) status = 'overs_complete';
    }

    // --- free hit bookkeeping for next ball ---
    if (d.outcome === 'noball') freeHit = true;
    else if (legal) freeHit = false;
    else freeHit = thisBallFreeHit; // a wide keeps the free hit pending
  }

  // --- project cards ---
  const batters: BatterCard[] = batOrder.map((id) => {
    const c = bat.get(id)!;
    return {
      playerId: id, name: nameOf(config, id),
      runs: c.runs, balls: c.balls, fours: c.fours, sixes: c.sixes,
      out: c.out, howOut: c.howOut,
      strikeRate: c.balls ? Math.round((c.runs / c.balls) * 10000) / 100 : 0,
    };
  });
  const bowlers: BowlerCard[] = bowlOrder.map((id) => {
    const c = bowl.get(id)!;
    const overs = c.legalBalls / 6;
    return {
      playerId: id, name: nameOf(config, id),
      legalBalls: c.legalBalls, maidens: c.maidens, runs: c.runs, wickets: c.wickets,
      economy: overs ? Math.round((c.runs / overs) * 100) / 100 : 0,
    };
  });
  extras.total = extras.wides + extras.noballs + extras.byes + extras.legbyes + extras.penalties;

  return {
    config, opening: open, deliveries,
    strikerId, nonStrikerId, bowlerId,
    totalRuns, wickets, legalBalls,
    batters, bowlers, extras, fallOfWickets: fow,
    freeHit, needNewBowler, needNewBatter, status,
  };
}

/** Begin an innings. */
export function startInnings(config: InningsConfig, open: InningsOpen): InningsState {
  return fold(config, open, []);
}

/** Apply one delivery. Returns the new state (or an error, state unchanged). */
export function scoreBall(state: InningsState, d: Delivery): ApplyResult {
  const err = validate(state, d);
  if (err) return { ok: false, error: err, state };
  const next = fold(state.config, state.opening, [...state.deliveries, d]);
  return { ok: true, state: next };
}

/** Undo the last delivery (event-sourced: drop + re-fold). */
export function undo(state: InningsState): ApplyResult {
  if (state.deliveries.length === 0) return { ok: false, error: 'nothing to undo', state };
  const next = fold(state.config, state.opening, state.deliveries.slice(0, -1));
  return { ok: true, state: next };
}

/** Current over as a readable string, e.g. "4.3". */
export function oversDisplay(state: InningsState): string {
  return oversStr(state.legalBalls);
}

/** Current run rate (runs per over). */
export function runRate(state: InningsState): number {
  const overs = state.legalBalls / 6;
  return overs ? Math.round((state.totalRuns / overs) * 100) / 100 : 0;
}

/** Required run rate to reach target in remaining balls (2nd innings). */
export function requiredRunRate(state: InningsState): number | null {
  if (state.config.target === undefined) return null;
  const need = state.config.target - state.totalRuns;
  const ballsLeft = state.config.maxOvers * 6 - state.legalBalls;
  if (ballsLeft <= 0 || need <= 0) return null;
  return Math.round((need / (ballsLeft / 6)) * 100) / 100;
}
