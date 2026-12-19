import 'package:test/test.dart';
import 'package:cricpulse_app/engine/engine.dart';
import 'package:cricpulse_app/engine/models.dart';

List<PlayerRef> playersList(String prefix, int n) =>
    List.generate(n, (i) => PlayerRef('$prefix${i + 1}', '$prefix ${i + 1}'));

InningsState newInnings({
  int maxOvers = 20,
  List<PlayerRef>? battingOrder,
  List<PlayerRef>? bowlers,
  int? target,
}) {
  final config = InningsConfig(
    maxOvers: maxOvers,
    battingOrder: battingOrder ?? playersList('BAT', 11),
    bowlers: bowlers ?? playersList('BWL', 6),
    target: target,
  );
  return startInnings(
    config,
    const InningsOpen(strikerId: 'BAT1', nonStrikerId: 'BAT2', bowlerId: 'BWL1'),
  );
}

InningsState play(InningsState s, List<Delivery> ds) {
  for (final d in ds) {
    final r = scoreBall(s, d);
    expect(r.ok, isTrue, reason: r.error);
    s = r.state;
  }
  return s;
}

BatterCard bat(InningsState s, String id) =>
    s.batters.firstWhere((x) => x.playerId == id);
BowlerCard bwl(InningsState s, String id) =>
    s.bowlers.firstWhere((x) => x.playerId == id);

void main() {
  test('opening state', () {
    final s = newInnings();
    expect(s.totalRuns, 0);
    expect(s.wickets, 0);
    expect(s.strikerId, 'BAT1');
    expect(s.status, InningsResultKind.inProgress);
  });

  test('single run rotates strike', () {
    final s = play(newInnings(), [const Delivery(outcome: Outcome.runs, runs: 1)]);
    expect(s.totalRuns, 1);
    expect(s.strikerId, 'BAT2');
  });

  test('four counted, no rotation', () {
    final s = play(newInnings(), [const Delivery(outcome: Outcome.runs, runs: 4)]);
    expect(s.strikerId, 'BAT1');
    expect(bat(s, 'BAT1').fours, 1);
  });

  test('six and strike rate', () {
    final s = play(newInnings(), [
      const Delivery(outcome: Outcome.runs, runs: 6),
      const Delivery(outcome: Outcome.runs, runs: 0),
    ]);
    expect(bat(s, 'BAT1').sixes, 1);
    expect(bat(s, 'BAT1').strikeRate, 300);
  });

  test('over completes, strike swaps, needs new bowler', () {
    var s = newInnings();
    s = play(s, List.generate(6, (_) => const Delivery(outcome: Outcome.runs, runs: 0)));
    expect(s.legalBalls, 6);
    expect(s.needNewBowler, isTrue);
    expect(s.strikerId, 'BAT2');
    expect(scoreBall(s, const Delivery(outcome: Outcome.runs, runs: 0)).ok, isFalse);
    final good = scoreBall(s, const Delivery(outcome: Outcome.runs, runs: 0, bowlerId: 'BWL2'));
    expect(good.ok, isTrue);
    expect(good.state.bowlerId, 'BWL2');
  });

  test('maiden over', () {
    var s = newInnings();
    s = play(s, List.generate(6, (_) => const Delivery(outcome: Outcome.runs, runs: 0)));
    expect(bwl(s, 'BWL1').maidens, 1);
  });

  test('wide: illegal, +1, no ball faced', () {
    final s = play(newInnings(), [const Delivery(outcome: Outcome.wide, runs: 1)]);
    expect(s.totalRuns, 1);
    expect(s.legalBalls, 0);
    expect(s.extras.wides, 1);
    expect(bat(s, 'BAT1').balls, 0);
  });

  test('no-ball: +1 + off-bat, free hit next', () {
    final s = play(newInnings(), [const Delivery(outcome: Outcome.noball, runs: 4)]);
    expect(s.totalRuns, 5);
    expect(s.freeHit, isTrue);
    expect(bat(s, 'BAT1').runs, 4);
  });

  test('free hit: only run-out', () {
    final s = play(newInnings(), [const Delivery(outcome: Outcome.noball, runs: 0)]);
    final bad = scoreBall(s,
        const Delivery(outcome: Outcome.runs, runs: 0, wicket: WicketInput(type: WicketType.bowled, who: WhoOut.striker)));
    expect(bad.ok, isFalse);
  });

  test('byes not charged to bowler', () {
    final s = play(newInnings(), [const Delivery(outcome: Outcome.bye, runs: 2)]);
    expect(s.extras.byes, 2);
    expect(bwl(s, 'BWL1').runs, 0);
    expect(bat(s, 'BAT1').balls, 1);
  });

  test('wicket bowled: new batter on strike', () {
    final s = play(newInnings(), [
      const Delivery(outcome: Outcome.runs, runs: 0),
      const Delivery(outcome: Outcome.runs, runs: 0, wicket: WicketInput(type: WicketType.bowled, who: WhoOut.striker), newBatterId: 'BAT3'),
    ]);
    expect(s.wickets, 1);
    expect(s.strikerId, 'BAT3');
    expect(bat(s, 'BAT1').out, isTrue);
    expect(bwl(s, 'BWL1').wickets, 1);
  });

  test('run-out not credited to bowler', () {
    final s = play(newInnings(), [
      const Delivery(outcome: Outcome.runs, runs: 0, wicket: WicketInput(type: WicketType.runout, who: WhoOut.nonstriker), newBatterId: 'BAT3'),
    ]);
    expect(bwl(s, 'BWL1').wickets, 0);
    expect(s.nonStrikerId, 'BAT3');
  });

  test('all out ends innings', () {
    final s = newInnings(battingOrder: playersList('BAT', 2));
    final r = scoreBall(s, const Delivery(outcome: Outcome.runs, runs: 0, wicket: WicketInput(type: WicketType.bowled, who: WhoOut.striker)));
    expect(r.ok, isTrue);
    expect(r.state.status, InningsResultKind.allOut);
    expect(scoreBall(r.state, const Delivery(outcome: Outcome.runs, runs: 1)).ok, isFalse);
  });

  test('target reached ends innings', () {
    var s = newInnings(target: 5);
    s = play(s, [const Delivery(outcome: Outcome.runs, runs: 4)]);
    final r = scoreBall(s, const Delivery(outcome: Outcome.runs, runs: 1));
    expect(r.state.status, InningsResultKind.targetReached);
  });

  test('undo reverts last delivery', () {
    var s = play(newInnings(), [
      const Delivery(outcome: Outcome.runs, runs: 4),
      const Delivery(outcome: Outcome.runs, runs: 1),
    ]);
    expect(s.totalRuns, 5);
    final r = undo(s);
    expect(r.state.totalRuns, 4);
    expect(r.state.strikerId, 'BAT1');
  });

  test('extras total reconciles', () {
    final s = play(newInnings(), [
      const Delivery(outcome: Outcome.wide, runs: 1),
      const Delivery(outcome: Outcome.noball, runs: 1),
      const Delivery(outcome: Outcome.bye, runs: 4),
      const Delivery(outcome: Outcome.legbye, runs: 2),
      const Delivery(outcome: Outcome.runs, runs: 3),
    ]);
    expect(s.totalRuns, 12);
    final batRuns = s.batters.fold<int>(0, (a, b) => a + b.runs);
    expect(batRuns + s.extras.total, s.totalRuns);
  });
}
