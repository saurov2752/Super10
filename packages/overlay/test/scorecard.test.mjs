// Verify the full-scorecard projection against real engine states.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { startInnings, scoreBall } from '../../scoring-engine/src/index.ts';

const require = createRequire(import.meta.url);
const { formatFullCard } = require('../render.js');

const config = {
  maxOvers: 20,
  battingOrder: [
    { id: 'p1', name: 'Tamim' }, { id: 'p2', name: 'Liton' }, { id: 'p3', name: 'Shanto' },
  ],
  bowlers: [{ id: 'b1', name: 'Taskin' }, { id: 'b2', name: 'Mustafiz' }],
};
const open = { strikerId: 'p1', nonStrikerId: 'p2', bowlerId: 'b1' };

function play(ds) {
  let s = startInnings(config, open);
  for (const d of ds) { const r = scoreBall(s, d); assert.ok(r.ok, r.error); s = r.state; }
  return s;
}

test('full card has batting, bowling, extras, header', () => {
  const s = play([
    { outcome: 'runs', runs: 4 },
    { outcome: 'wide', runs: 2 },
    { outcome: 'runs', runs: 1 },
  ]);
  const c = formatFullCard(s);
  assert.equal(c.header.score, '7/0');
  assert.equal(c.batting.length, 2);
  assert.equal(c.batting[0].name, 'Tamim');
  assert.equal(c.extras.wides, 2);
  assert.ok(c.bowling[0].overs === '0.2');
});

test('dismissed batter shows howOut; not-out batters flagged', () => {
  const s = play([
    { outcome: 'runs', runs: 0, wicket: { type: 'bowled', who: 'striker' }, newBatterId: 'p3' },
  ]);
  const c = formatFullCard(s);
  const tamim = c.batting.find((b) => b.name === 'Tamim');
  assert.equal(tamim.out, true);
  assert.equal(tamim.howOut, 'bowled');
  assert.equal(c.fallOfWickets.length, 1);
  assert.equal(c.fallOfWickets[0].batter, 'Tamim');
  const shanto = c.batting.find((b) => b.name === 'Shanto');
  assert.equal(shanto.notOut, true);
});

test('result text reflects status', () => {
  let s = startInnings({ ...config, maxOvers: 1 }, open);
  for (let i = 0; i < 6; i++) s = scoreBall(s, { outcome: 'runs', runs: 1 }).state;
  const c = formatFullCard(s);
  assert.equal(c.result, 'Innings complete');
});
