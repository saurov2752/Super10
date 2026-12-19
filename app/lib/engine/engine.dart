// Cricket scoring engine — core logic (Dart port of @cricpulse/scoring-engine).
// Pure, event-sourced, no I/O. Behaviour mirrors the TypeScript reference exactly.

import 'models.dart';

const String _empty = '';

String _oversStr(int legalBalls) => '${legalBalls ~/ 6}.${legalBalls % 6}';

String _nameOf(InningsConfig config, String id) {
  for (final p in config.battingOrder) {
    if (p.id == id) return p.name;
  }
  for (final p in config.bowlers) {
    if (p.id == id) return p.name;
  }
  return id;
}

double _round2(double v) => (v * 100).round() / 100;

/// Validate a delivery against the current state. Returns an error, or null if ok.
String? validate(InningsState state, Delivery d) {
  if (state.status != InningsResultKind.inProgress) {
    return 'innings is already complete';
  }
  final battersInSide = state.config.battingOrder.length;
  final willContinue = state.wickets + 1 < battersInSide - 1;
  if (d.wicket != null && willContinue && d.newBatterId == null) {
    return 'a wicket fell and the innings continues: newBatterId is required';
  }
  if (state.needNewBatter && d.newBatterId == null) {
    return 'a wicket fell: newBatterId is required';
  }
  if (state.needNewBowler && d.bowlerId == null) {
    return 'over complete: bowlerId is required for the new over';
  }
  if (d.runs < 0 || d.runs > 7) return 'runs out of range';
  if (d.outcome == Outcome.wide && d.runs < 1) return 'a wide is at least 1 run';

  final w = d.wicket;
  if (w != null) {
    if (d.outcome == Outcome.wide &&
        !(w.type == WicketType.runout ||
            w.type == WicketType.stumped ||
            w.type == WicketType.hitwicket)) {
      return '${w.type.name} is not possible off a wide';
    }
    if (d.outcome == Outcome.noball && w.type != WicketType.runout) {
      return 'only a run-out is possible off a no-ball';
    }
    if (state.freeHit && w.type != WicketType.runout) {
      return 'on a free hit a batter can only be run out';
    }
  }
  return null;
}

class _BCard {
  int runs = 0, balls = 0, fours = 0, sixes = 0;
  bool out = false;
  String? howOut;
}

class _WCard {
  int legalBalls = 0, maidens = 0, runs = 0, wickets = 0;
}

InningsState _fold(
  InningsConfig config,
  InningsOpen open,
  List<Delivery> deliveries,
) {
  var strikerId = open.strikerId;
  var nonStrikerId = open.nonStrikerId;
  var bowlerId = open.bowlerId;

  var totalRuns = 0;
  var wickets = 0;
  var legalBalls = 0;
  var freeHit = false;
  var needNewBowler = false;
  var needNewBatter = false;
  var status = InningsResultKind.inProgress;

  var wides = 0, noballs = 0, byes = 0, legbyes = 0, penalties = 0;
  final fow = <FallOfWicket>[];

  final bat = <String, _BCard>{};
  final batOrder = <String>[];
  _BCard batter(String id) {
    var c = bat[id];
    if (c == null) {
      c = _BCard();
      bat[id] = c;
      batOrder.add(id);
    }
    return c;
  }

  final bowl = <String, _WCard>{};
  final bowlOrder = <String>[];
  _WCard bowlerC(String id) {
    var c = bowl[id];
    if (c == null) {
      c = _WCard();
      bowl[id] = c;
      bowlOrder.add(id);
    }
    return c;
  }

  batter(strikerId);
  batter(nonStrikerId);
  bowlerC(bowlerId);

  var overCharged = 0;
  final battersInSide = config.battingOrder.length;

  for (final d in deliveries) {
    if (needNewBowler && d.bowlerId != null) {
      bowlerId = d.bowlerId!;
      bowlerC(bowlerId);
      needNewBowler = false;
      overCharged = 0;
    }
    if (needNewBatter && d.newBatterId != null) {
      if (strikerId == _empty) {
        strikerId = d.newBatterId!;
      } else if (nonStrikerId == _empty) {
        nonStrikerId = d.newBatterId!;
      }
      batter(d.newBatterId!);
      needNewBatter = false;
    }

    final thisBallFreeHit = freeHit;
    final sb = batter(strikerId);
    final bw = bowlerC(bowlerId);

    final legal = d.outcome == Outcome.runs ||
        d.outcome == Outcome.bye ||
        d.outcome == Outcome.legbye;
    var runsToTeam = 0;
    var rotate = false;
    var chargedToBowler = 0;

    switch (d.outcome) {
      case Outcome.runs:
        runsToTeam = d.runs;
        sb.runs += d.runs;
        sb.balls += 1;
        if (d.runs == 4) sb.fours += 1;
        if (d.runs == 6) sb.sixes += 1;
        chargedToBowler = d.runs;
        rotate = d.runs % 2 == 1;
        break;
      case Outcome.bye:
        runsToTeam = d.runs;
        sb.balls += 1;
        byes += d.runs;
        rotate = d.runs % 2 == 1;
        break;
      case Outcome.legbye:
        runsToTeam = d.runs;
        sb.balls += 1;
        legbyes += d.runs;
        rotate = d.runs % 2 == 1;
        break;
      case Outcome.wide:
        final w = d.runs < 1 ? 1 : d.runs;
        runsToTeam = w;
        wides += w;
        chargedToBowler = w;
        rotate = (w - 1) % 2 == 1;
        break;
      case Outcome.noball:
        final offBat = d.runs;
        runsToTeam = 1 + offBat;
        noballs += 1;
        sb.runs += offBat;
        sb.balls += 1;
        if (offBat == 4) sb.fours += 1;
        if (offBat == 6) sb.sixes += 1;
        chargedToBowler = 1 + offBat;
        rotate = offBat % 2 == 1;
        break;
    }

    totalRuns += runsToTeam;
    bw.runs += chargedToBowler;
    overCharged += chargedToBowler;

    if (legal) {
      legalBalls += 1;
      bw.legalBalls += 1;
    }

    if (rotate) {
      final t = strikerId;
      strikerId = nonStrikerId;
      nonStrikerId = t;
    }

    final w = d.wicket;
    if (w != null) {
      if (w.type == WicketType.runout && w.crossedBeforeRunout) {
        final t = strikerId;
        strikerId = nonStrikerId;
        nonStrikerId = t;
      }
      final outId = w.who == WhoOut.striker ? strikerId : nonStrikerId;
      final bc = batter(outId);
      bc.out = true;
      bc.howOut = w.type.name;
      wickets += 1;
      if (w.type != WicketType.runout && w.type != WicketType.retired) {
        bw.wickets += 1;
      }
      fow.add(FallOfWicket(
        wicketNumber: wickets,
        score: totalRuns,
        overs: _oversStr(legalBalls),
        batterOutId: outId,
      ));
      if (w.who == WhoOut.striker) {
        strikerId = _empty;
      } else {
        nonStrikerId = _empty;
      }

      if (wickets >= battersInSide - 1) {
        status = InningsResultKind.allOut;
      } else if (d.newBatterId != null) {
        if (strikerId == _empty) {
          strikerId = d.newBatterId!;
        } else if (nonStrikerId == _empty) {
          nonStrikerId = d.newBatterId!;
        }
        batter(d.newBatterId!);
      } else {
        needNewBatter = true;
      }
    }

    if (status == InningsResultKind.inProgress &&
        config.target != null &&
        totalRuns >= config.target!) {
      status = InningsResultKind.targetReached;
    }

    if (status == InningsResultKind.inProgress &&
        legal &&
        legalBalls % 6 == 0) {
      if (overCharged == 0) bw.maidens += 1;
      final t = strikerId;
      strikerId = nonStrikerId;
      nonStrikerId = t;
      needNewBowler = true;
      if (legalBalls >= config.maxOvers * 6) {
        status = InningsResultKind.oversComplete;
      }
    }

    if (d.outcome == Outcome.noball) {
      freeHit = true;
    } else if (legal) {
      freeHit = false;
    } else {
      freeHit = thisBallFreeHit;
    }
  }

  final batters = batOrder.map((id) {
    final c = bat[id]!;
    return BatterCard(
      playerId: id,
      name: _nameOf(config, id),
      runs: c.runs,
      balls: c.balls,
      fours: c.fours,
      sixes: c.sixes,
      out: c.out,
      howOut: c.howOut,
      strikeRate: c.balls > 0 ? _round2(c.runs / c.balls * 100) : 0,
    );
  }).toList();

  final bowlers = bowlOrder.map((id) {
    final c = bowl[id]!;
    final overs = c.legalBalls / 6;
    return BowlerCard(
      playerId: id,
      name: _nameOf(config, id),
      legalBalls: c.legalBalls,
      maidens: c.maidens,
      runs: c.runs,
      wickets: c.wickets,
      economy: overs > 0 ? _round2(c.runs / overs) : 0,
    );
  }).toList();

  final extras = Extras(
    wides: wides,
    noballs: noballs,
    byes: byes,
    legbyes: legbyes,
    penalties: penalties,
    total: wides + noballs + byes + legbyes + penalties,
  );

  return InningsState(
    config: config,
    opening: open,
    deliveries: deliveries,
    strikerId: strikerId,
    nonStrikerId: nonStrikerId,
    bowlerId: bowlerId,
    totalRuns: totalRuns,
    wickets: wickets,
    legalBalls: legalBalls,
    batters: batters,
    bowlers: bowlers,
    extras: extras,
    fallOfWickets: fow,
    freeHit: freeHit,
    needNewBowler: needNewBowler,
    needNewBatter: needNewBatter,
    status: status,
  );
}

InningsState startInnings(InningsConfig config, InningsOpen open) =>
    _fold(config, open, const []);

ApplyResult scoreBall(InningsState state, Delivery d) {
  final err = validate(state, d);
  if (err != null) return ApplyResult(ok: false, error: err, state: state);
  final next = _fold(state.config, state.opening, [...state.deliveries, d]);
  return ApplyResult(ok: true, state: next);
}

ApplyResult undo(InningsState state) {
  if (state.deliveries.isEmpty) {
    return ApplyResult(ok: false, error: 'nothing to undo', state: state);
  }
  final next = _fold(state.config, state.opening,
      state.deliveries.sublist(0, state.deliveries.length - 1));
  return ApplyResult(ok: true, state: next);
}

String oversDisplay(InningsState state) => _oversStr(state.legalBalls);

double runRate(InningsState state) {
  final overs = state.legalBalls / 6;
  return overs > 0 ? _round2(state.totalRuns / overs) : 0;
}

double? requiredRunRate(InningsState state) {
  if (state.config.target == null) return null;
  final need = state.config.target! - state.totalRuns;
  final ballsLeft = state.config.maxOvers * 6 - state.legalBalls;
  if (ballsLeft <= 0 || need <= 0) return null;
  return _round2(need / (ballsLeft / 6));
}
