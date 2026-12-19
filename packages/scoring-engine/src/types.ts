// ============================================================================
// Cricket Scoring Engine — Type definitions
// Event-sourced: an innings is a fold over an ordered list of Delivery events.
// current state = reduce(deliveries); undo = drop last delivery and re-fold.
// ============================================================================

/** Kind of delivery as entered by the scorer. */
export type Outcome =
  | 'runs' // legal ball, `runs` = runs off the bat (0..6; 4/6 boundaries)
  | 'bye' // legal ball, `runs` = byes run (not charged to bowler)
  | 'legbye' // legal ball, `runs` = leg-byes run (not charged to bowler)
  | 'wide' // illegal ball, `runs` = total runs incl. 1 penalty (>=1)
  | 'noball'; // illegal ball, `runs` = runs off the bat; +1 penalty auto

export type WicketType =
  | 'bowled'
  | 'caught'
  | 'lbw'
  | 'runout'
  | 'stumped'
  | 'hitwicket'
  | 'retired'; // retired out

/** Which batter is dismissed (run-out can be either end). */
export type WhoOut = 'striker' | 'nonstriker';

export interface WicketInput {
  type: WicketType;
  who: WhoOut;
  fielderId?: string;
  /** For run-outs: did the batters cross before the run-out was effected? */
  crossedBeforeRunout?: boolean;
}

/** One delivery as entered at the scoring pad. */
export interface Delivery {
  outcome: Outcome;
  runs: number;
  wicket?: WicketInput;
  /** Required when a wicket fell on the previous ball and innings continues. */
  newBatterId?: string;
  /** Required on the first ball of a new over (and the opening ball). */
  bowlerId?: string;
}

export interface PlayerRef {
  id: string;
  name: string;
}

export interface InningsConfig {
  maxOvers: number;
  /** Ordered batting line-up (openers first). */
  battingOrder: PlayerRef[];
  bowlers: PlayerRef[];
  /** Target to win (2nd innings). totalRuns >= target ends the innings. */
  target?: number;
}

export interface InningsOpen {
  strikerId: string;
  nonStrikerId: string;
  bowlerId: string;
}

// --- Derived / projected state (always recomputed, never hand-edited) --------

export interface BatterCard {
  playerId: string;
  name: string;
  runs: number;
  balls: number;
  fours: number;
  sixes: number;
  out: boolean;
  howOut?: string;
  strikeRate: number; // runs/balls*100
}

export interface BowlerCard {
  playerId: string;
  name: string;
  legalBalls: number;
  maidens: number;
  runs: number; // runs charged (excludes byes/leg-byes)
  wickets: number;
  economy: number; // runs / overs
}

export interface Extras {
  wides: number;
  noballs: number;
  byes: number;
  legbyes: number;
  penalties: number;
  total: number;
}

export interface FallOfWicket {
  wicketNumber: number;
  score: number;
  overs: string; // e.g. "4.3"
  batterOutId: string;
}

export type InningsResultKind =
  | 'in_progress'
  | 'all_out'
  | 'overs_complete'
  | 'target_reached';

export interface InningsState {
  config: InningsConfig;
  opening: InningsOpen;
  deliveries: Delivery[];

  strikerId: string;
  nonStrikerId: string;
  bowlerId: string;

  totalRuns: number;
  wickets: number;
  legalBalls: number; // balls bowled this innings (legal only)

  batters: BatterCard[];
  bowlers: BowlerCard[];
  extras: Extras;
  fallOfWickets: FallOfWicket[];

  freeHit: boolean; // next legal delivery is a free hit
  needNewBowler: boolean; // an over just ended; next delivery needs bowlerId
  needNewBatter: boolean; // a wicket just fell; next delivery needs newBatterId
  status: InningsResultKind;
}

export interface ApplyResult {
  ok: boolean;
  error?: string;
  state: InningsState;
}
