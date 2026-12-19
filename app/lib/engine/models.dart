// Cricket scoring engine — model types (Dart port of @cricpulse/scoring-engine).
// Keep behaviour identical to the TypeScript reference; the test suite is shared.

enum Outcome { runs, bye, legbye, wide, noball }

enum WicketType { bowled, caught, lbw, runout, stumped, hitwicket, retired }

enum WhoOut { striker, nonstriker }

class WicketInput {
  final WicketType type;
  final WhoOut who;
  final String? fielderId;
  final bool crossedBeforeRunout;
  const WicketInput({
    required this.type,
    required this.who,
    this.fielderId,
    this.crossedBeforeRunout = false,
  });
}

class Delivery {
  final Outcome outcome;
  final int runs;
  final WicketInput? wicket;
  final String? newBatterId;
  final String? bowlerId;
  const Delivery({
    required this.outcome,
    required this.runs,
    this.wicket,
    this.newBatterId,
    this.bowlerId,
  });
}

class PlayerRef {
  final String id;
  final String name;
  const PlayerRef(this.id, this.name);
}

class InningsConfig {
  final int maxOvers;
  final List<PlayerRef> battingOrder;
  final List<PlayerRef> bowlers;
  final int? target;
  const InningsConfig({
    required this.maxOvers,
    required this.battingOrder,
    required this.bowlers,
    this.target,
  });
}

class InningsOpen {
  final String strikerId;
  final String nonStrikerId;
  final String bowlerId;
  const InningsOpen({
    required this.strikerId,
    required this.nonStrikerId,
    required this.bowlerId,
  });
}

class BatterCard {
  final String playerId;
  final String name;
  final int runs;
  final int balls;
  final int fours;
  final int sixes;
  final bool out;
  final String? howOut;
  final double strikeRate;
  const BatterCard({
    required this.playerId,
    required this.name,
    required this.runs,
    required this.balls,
    required this.fours,
    required this.sixes,
    required this.out,
    required this.howOut,
    required this.strikeRate,
  });
}

class BowlerCard {
  final String playerId;
  final String name;
  final int legalBalls;
  final int maidens;
  final int runs;
  final int wickets;
  final double economy;
  const BowlerCard({
    required this.playerId,
    required this.name,
    required this.legalBalls,
    required this.maidens,
    required this.runs,
    required this.wickets,
    required this.economy,
  });
}

class Extras {
  final int wides;
  final int noballs;
  final int byes;
  final int legbyes;
  final int penalties;
  final int total;
  const Extras({
    required this.wides,
    required this.noballs,
    required this.byes,
    required this.legbyes,
    required this.penalties,
    required this.total,
  });
}

class FallOfWicket {
  final int wicketNumber;
  final int score;
  final String overs;
  final String batterOutId;
  const FallOfWicket({
    required this.wicketNumber,
    required this.score,
    required this.overs,
    required this.batterOutId,
  });
}

enum InningsResultKind { inProgress, allOut, oversComplete, targetReached }

class InningsState {
  final InningsConfig config;
  final InningsOpen opening;
  final List<Delivery> deliveries;
  final String strikerId;
  final String nonStrikerId;
  final String bowlerId;
  final int totalRuns;
  final int wickets;
  final int legalBalls;
  final List<BatterCard> batters;
  final List<BowlerCard> bowlers;
  final Extras extras;
  final List<FallOfWicket> fallOfWickets;
  final bool freeHit;
  final bool needNewBowler;
  final bool needNewBatter;
  final InningsResultKind status;
  const InningsState({
    required this.config,
    required this.opening,
    required this.deliveries,
    required this.strikerId,
    required this.nonStrikerId,
    required this.bowlerId,
    required this.totalRuns,
    required this.wickets,
    required this.legalBalls,
    required this.batters,
    required this.bowlers,
    required this.extras,
    required this.fallOfWickets,
    required this.freeHit,
    required this.needNewBowler,
    required this.needNewBatter,
    required this.status,
  });
}

class ApplyResult {
  final bool ok;
  final String? error;
  final InningsState state;
  const ApplyResult({required this.ok, this.error, required this.state});
}
