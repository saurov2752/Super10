import { test } from 'node:test';
import assert from 'node:assert/strict';
import { startInnings, scoreBall, undo, runRate, requiredRunRate } from '../src/engine.ts';
import type { InningsConfig, InningsOpen, InningsState, Delivery } from '../src/types.ts';

function players(prefix: string, n: number) {
  return Array.from({ length: n }, (_, i) => ({ id: `${prefix}${i + 1}`, name: `${prefix} ${i + 1}` }));
}

function newInnings(opts: Partial<InningsConfig> = {}): InningsState {
  const config: InningsConfig = {
    maxOvers: opts.maxOvers ?? 20,
    battingOrder: opts.battingOrder ?? players('BAT', 11),
    bowlers: opts.bowlers ?? players('BWL', 6),
    target: opts.target,
  };
  const open: InningsOpen = { strikerId: 'BAT1', nonStrikerId: 'BAT2', bowlerId: 'BWL1' };
  return startInnings(config, open);
}

// Apply a list of deliveries, asserting each succeeds, return final state.
function play(s: InningsState, ds: Delivery[]): InningsState {
  for (const d of ds) {
    const r = scoreBall(s, d);
    assert.equal(r.ok, true, r.error);
    s = r.state;
  }
  return s;
}

test('opening state is empty and correct', () => {
  const s = newInnings();
  assert.equal(s.totalRuns, 0);
  assert.equal(s.wickets, 0);
  assert.equal(s.legalBalls, 0);
  assert.equal(s.strikerId, 'BAT1');
  assert.equal(s.nonStrikerId, 'BAT2');
  assert.equal(s.status, 'in_progress');
});

test('single run rotates strike', () => {
  const s = play(newInnings(), [{ outcome: 'runs', runs: 1 }]);
  assert.equal(s.totalRuns, 1);
  assert.equal(s.legalBalls, 1);
  assert.equal(s.strikerId, 'BAT2'); // rotated
  assert.equal(s.nonStrikerId, 'BAT1');
});

test('boundary four: no rotation, counted to batter', () => {
  const s = play(newInnings(), [{ outcome: 'runs', runs: 4 }]);
  assert.equal(s.totalRuns, 4);
  assert.equal(s.strikerId, 'BAT1');
  const b = s.batters.find((x) => x.playerId === 'BAT1')!;
  assert.equal(b.runs, 4);
  assert.equal(b.fours, 1);
  assert.equal(b.balls, 1);
});

test('six counted and strike rate computed', () => {
  const s = play(newInnings(), [{ outcome: 'runs', runs: 6 }, { outcome: 'runs', runs: 0 }]);
  const b = s.batters.find((x) => x.playerId === 'BAT1')!;
  assert.equal(b.sixes, 1);
  assert.equal(b.balls, 2);
  assert.equal(b.strikeRate, 300); // 6 runs off 2 balls
});

test('over completes after 6 legal balls, strike swaps, needs new bowler', () => {
  let s = newInnings();
  // 6 dot balls
  s = play(s, Array.from({ length: 6 }, () => ({ outcome: 'runs', runs: 0 } as Delivery)));
  assert.equal(s.legalBalls, 6);
  assert.equal(s.needNewBowler, true);
  assert.equal(s.strikerId, 'BAT2'); // 6 dots, no running; over-end swap puts BAT2 on strike
  // next ball must supply bowlerId
  const bad = scoreBall(s, { outcome: 'runs', runs: 0 });
  assert.equal(bad.ok, false);
  const good = scoreBall(s, { outcome: 'runs', runs: 0, bowlerId: 'BWL2' });
  assert.equal(good.ok, true);
  assert.equal(good.state.bowlerId, 'BWL2');
});

test('maiden over: 6 dots = 1 maiden for bowler', () => {
  let s = newInnings();
  s = play(s, Array.from({ length: 6 }, () => ({ outcome: 'runs', runs: 0 } as Delivery)));
  const bwl = s.bowlers.find((x) => x.playerId === 'BWL1')!;
  assert.equal(bwl.maidens, 1);
  assert.equal(bwl.runs, 0);
  assert.equal(bwl.legalBalls, 6);
});

test('wide: illegal ball, +1, bowler charged, no ball faced', () => {
  const s = play(newInnings(), [{ outcome: 'wide', runs: 1 }]);
  assert.equal(s.totalRuns, 1);
  assert.equal(s.legalBalls, 0); // wide does not count
  assert.equal(s.extras.wides, 1);
  const bwl = s.bowlers.find((x) => x.playerId === 'BWL1')!;
  assert.equal(bwl.runs, 1);
  const b = s.batters.find((x) => x.playerId === 'BAT1')!;
  assert.equal(b.balls, 0); // batter faced no ball
});

test('wide with byes run (total 2) rotates strike', () => {
  const s = play(newInnings(), [{ outcome: 'wide', runs: 2 }]);
  assert.equal(s.totalRuns, 2);
  assert.equal(s.strikerId, 'BAT2'); // ran 1 -> rotate
});

test('no-ball: +1 penalty + off-bat to batter, free hit next', () => {
  let s = play(newInnings(), [{ outcome: 'noball', runs: 4 }]);
  assert.equal(s.totalRuns, 5); // 1 + 4
  assert.equal(s.legalBalls, 0);
  assert.equal(s.extras.noballs, 1);
  assert.equal(s.freeHit, true);
  const b = s.batters.find((x) => x.playerId === 'BAT1')!;
  assert.equal(b.runs, 4);
  assert.equal(b.fours, 1);
});

test('free hit: only run-out allowed', () => {
  let s = play(newInnings(), [{ outcome: 'noball', runs: 0 }]);
  assert.equal(s.freeHit, true);
  const bad = scoreBall(s, { outcome: 'runs', runs: 0, wicket: { type: 'bowled', who: 'striker' } });
  assert.equal(bad.ok, false);
  const ok = scoreBall(s, { outcome: 'runs', runs: 0, wicket: { type: 'runout', who: 'striker' }, newBatterId: 'BAT3' });
  // run out allowed even on free hit (though innings continues)
  assert.equal(ok.ok, true);
});

test('free hit persists through a wide', () => {
  let s = play(newInnings(), [{ outcome: 'noball', runs: 0 }, { outcome: 'wide', runs: 1 }]);
  assert.equal(s.freeHit, true); // still a free hit after the wide
});

test('byes: extras up, bowler NOT charged, ball faced, legal', () => {
  const s = play(newInnings(), [{ outcome: 'bye', runs: 2 }]);
  assert.equal(s.totalRuns, 2);
  assert.equal(s.legalBalls, 1);
  assert.equal(s.extras.byes, 2);
  const bwl = s.bowlers.find((x) => x.playerId === 'BWL1')!;
  assert.equal(bwl.runs, 0); // byes not charged
  const b = s.batters.find((x) => x.playerId === 'BAT1')!;
  assert.equal(b.balls, 1);
  assert.equal(b.runs, 0);
});

test('leg-bye odd rotates strike', () => {
  const s = play(newInnings(), [{ outcome: 'legbye', runs: 1 }]);
  assert.equal(s.extras.legbyes, 1);
  assert.equal(s.strikerId, 'BAT2');
});

test('wicket bowled: wicket++, new batter comes to strike', () => {
  let s = play(newInnings(), [
    { outcome: 'runs', runs: 0 },
    { outcome: 'runs', runs: 0, wicket: { type: 'bowled', who: 'striker' }, newBatterId: 'BAT3' },
  ]);
  assert.equal(s.wickets, 1);
  assert.equal(s.strikerId, 'BAT3'); // new batter on strike at the out end
  const out = s.batters.find((x) => x.playerId === 'BAT1')!;
  assert.equal(out.out, true);
  assert.equal(out.howOut, 'bowled');
  const bwl = s.bowlers.find((x) => x.playerId === 'BWL1')!;
  assert.equal(bwl.wickets, 1);
  assert.equal(s.fallOfWickets.length, 1);
});

test('run-out is not credited to the bowler', () => {
  let s = play(newInnings(), [
    { outcome: 'runs', runs: 0, wicket: { type: 'runout', who: 'nonstriker' }, newBatterId: 'BAT3' },
  ]);
  assert.equal(s.wickets, 1);
  const bwl = s.bowlers.find((x) => x.playerId === 'BWL1')!;
  assert.equal(bwl.wickets, 0);
  assert.equal(s.nonStrikerId, 'BAT3'); // non-striker out -> new batter at that end
});

test('all out ends the innings (last man cannot bat)', () => {
  // 2-player side: 1 wicket = all out
  let s = newInnings({ battingOrder: players('BAT', 2) });
  const r = scoreBall(s, { outcome: 'runs', runs: 0, wicket: { type: 'bowled', who: 'striker' } });
  assert.equal(r.ok, true);
  assert.equal(r.state.status, 'all_out');
  assert.equal(r.state.needNewBatter, false);
  // further scoring rejected
  const after = scoreBall(r.state, { outcome: 'runs', runs: 1 });
  assert.equal(after.ok, false);
});

test('target reached ends the innings', () => {
  let s = newInnings({ maxOvers: 20, target: 5 });
  s = play(s, [{ outcome: 'runs', runs: 4 }]);
  assert.equal(s.status, 'in_progress');
  const r = scoreBall(s, { outcome: 'runs', runs: 1 });
  assert.equal(r.ok, true);
  assert.equal(r.state.status, 'target_reached');
  assert.equal(r.state.totalRuns, 5);
});

test('overs complete ends the innings', () => {
  let s = newInnings({ maxOvers: 1 });
  s = play(s, Array.from({ length: 6 }, () => ({ outcome: 'runs', runs: 0 } as Delivery)));
  assert.equal(s.status, 'overs_complete');
});

test('undo reverts the last delivery exactly', () => {
  let s = play(newInnings(), [{ outcome: 'runs', runs: 4 }, { outcome: 'runs', runs: 1 }]);
  assert.equal(s.totalRuns, 5);
  assert.equal(s.strikerId, 'BAT2');
  const r = undo(s);
  assert.equal(r.ok, true);
  assert.equal(r.state.totalRuns, 4);
  assert.equal(r.state.strikerId, 'BAT1'); // rotation undone
  assert.equal(r.state.legalBalls, 1);
});

test('undo a wicket restores the batter', () => {
  let s = play(newInnings(), [
    { outcome: 'runs', runs: 0, wicket: { type: 'bowled', who: 'striker' }, newBatterId: 'BAT3' },
  ]);
  assert.equal(s.wickets, 1);
  const r = undo(s);
  assert.equal(r.state.wickets, 0);
  assert.equal(r.state.strikerId, 'BAT1');
  assert.equal(r.state.batters.find((x) => x.playerId === 'BAT1')!.out, false);
});

test('run rate and required run rate', () => {
  let s = newInnings({ maxOvers: 20, target: 61 });
  // 10 runs in 1 over (6 balls): rr = 10
  s = play(s, [
    { outcome: 'runs', runs: 4 }, { outcome: 'runs', runs: 0 }, { outcome: 'runs', runs: 2 },
    { outcome: 'runs', runs: 0 }, { outcome: 'runs', runs: 4 }, { outcome: 'runs', runs: 0 },
  ]);
  assert.equal(s.legalBalls, 6);
  assert.equal(runRate(s), 10);
  // need 61-10=51 off 19 overs
  const rrr = requiredRunRate(s)!;
  assert.ok(Math.abs(rrr - 51 / 19) < 0.01);
});

test('extras total reconciles with team total', () => {
  let s = play(newInnings(), [
    { outcome: 'wide', runs: 1 },
    { outcome: 'noball', runs: 1 },
    { outcome: 'bye', runs: 4 },
    { outcome: 'legbye', runs: 2 },
    { outcome: 'runs', runs: 3 },
  ]);
  // team = 1(wide) + 2(nb:1+1) + 4(bye) + 2(lb) + 3(bat) = 12
  assert.equal(s.totalRuns, 12);
  const batRuns = s.batters.reduce((a, b) => a + b.runs, 0);
  assert.equal(batRuns + s.extras.total, s.totalRuns);
});
