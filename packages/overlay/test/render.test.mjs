// Verify the overlay formatter against states produced by the REAL engine.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { startInnings, scoreBall } from '../../scoring-engine/src/index.ts';

const require = createRequire(import.meta.url);
const { formatScore } = require('../render.js');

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
  for (const d of ds) {
    const r = scoreBall(s, d);
    assert.ok(r.ok, r.error);
    s = r.state;
  }
  return s;
}

test('formats basic score, overs, CRR', () => {
  const s = play([
    { outcome: 'runs', runs: 4 },
    { outcome: 'wide', runs: 1 },
    { outcome: 'runs', runs: 1 },
  ]);
  const f = formatScore(s);
  assert.equal(f.score, '6/0');
  assert.equal(f.overs, '0.2'); // 2 legal balls
  assert.equal(f.maxOvers, 20);
  assert.ok(f.crr > 0);
});

test('striker/non-striker/bowler lines', () => {
  const s = play([{ outcome: 'runs', runs: 4 }]);
  const f = formatScore(s);
  assert.equal(f.striker.name, 'Tamim');
  assert.equal(f.striker.runs, 4);
  assert.equal(f.nonStriker.name, 'Liton');
  assert.ok(f.bowler.figures.startsWith('0.1-0-4-0'));
});

test('this-over symbols reset each over', () => {
  // full over of singles (6 legal) then one more ball in the new over
  const s = play([
    { outcome: 'runs', runs: 1 }, { outcome: 'runs', runs: 1 }, { outcome: 'runs', runs: 1 },
    { outcome: 'runs', runs: 1 }, { outcome: 'runs', runs: 1 }, { outcome: 'runs', runs: 1 },
    { outcome: 'runs', runs: 2, bowlerId: 'b2' },
  ]);
  const f = formatScore(s);
  assert.deepEqual(f.thisOver, ['2']); // only the new over's single ball
});

test('this-over keeps illegal balls within the over', () => {
  const s = play([
    { outcome: 'runs', runs: 1 },
    { outcome: 'wide', runs: 1 },
    { outcome: 'runs', runs: 4 },
  ]);
  const f = formatScore(s);
  assert.deepEqual(f.thisOver, ['1', 'wd', '4']);
});

test('free hit surfaces', () => {
  const s = play([{ outcome: 'noball', runs: 0 }]);
  const f = formatScore(s);
  assert.equal(f.freeHit, true);
});

test('required run rate in a chase', () => {
  const chaseConfig = { ...config, target: 50 };
  let s = startInnings(chaseConfig, open);
  s = scoreBall(s, { outcome: 'runs', runs: 4 }).state;
  const f = formatScore(s);
  assert.equal(f.required.runs, 46);
  assert.ok(f.required.rrr > 0);
});
