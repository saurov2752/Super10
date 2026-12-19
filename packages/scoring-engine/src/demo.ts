// Demo: score a short over and print a mini scorecard. Run: npm run demo
import { startInnings, scoreBall, oversDisplay, runRate } from './engine.ts';
import type { InningsConfig, InningsState, Delivery } from './types.ts';

const config: InningsConfig = {
  maxOvers: 20,
  battingOrder: [
    { id: 'p1', name: 'Tamim' }, { id: 'p2', name: 'Liton' },
    { id: 'p3', name: 'Shanto' }, { id: 'p4', name: 'Hridoy' },
  ],
  bowlers: [{ id: 'b1', name: 'Taskin' }, { id: 'b2', name: 'Mustafiz' }],
};

let s: InningsState = startInnings(config, { strikerId: 'p1', nonStrikerId: 'p2', bowlerId: 'b1' });

const script: Delivery[] = [
  { outcome: 'runs', runs: 4 },
  { outcome: 'wide', runs: 1 },
  { outcome: 'runs', runs: 1 },
  { outcome: 'runs', runs: 6 },
  { outcome: 'noball', runs: 1 },
  { outcome: 'legbye', runs: 1 },
  { outcome: 'runs', runs: 0, wicket: { type: 'bowled', who: 'striker' }, newBatterId: 'p3' },
  { outcome: 'runs', runs: 2 },
  { outcome: 'runs', runs: 1, bowlerId: 'b2' }, // start of over 2
];

for (const d of script) {
  const r = scoreBall(s, d);
  if (!r.ok) { console.log('REJECTED:', r.error); continue; }
  s = r.state;
}

console.log(`\nScore: ${s.totalRuns}/${s.wickets}  (${oversDisplay(s)} overs, RR ${runRate(s)})`);
console.log('\nBatting:');
for (const b of s.batters)
  console.log(`  ${b.name.padEnd(8)} ${String(b.runs).padStart(3)} (${b.balls})  4s:${b.fours} 6s:${b.sixes} SR:${b.strikeRate}${b.out ? '  OUT(' + b.howOut + ')' : b.playerId === s.strikerId ? '  *' : ''}`);
console.log('\nBowling:');
for (const w of s.bowlers)
  console.log(`  ${w.name.padEnd(9)} ${Math.floor(w.legalBalls / 6)}.${w.legalBalls % 6}-${w.maidens}-${w.runs}-${w.wickets}  econ:${w.economy}`);
console.log(`\nExtras: ${s.extras.total} (wd ${s.extras.wides}, nb ${s.extras.noballs}, b ${s.extras.byes}, lb ${s.extras.legbyes})`);
