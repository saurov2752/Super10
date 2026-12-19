// Pure formatting of an InningsState into display-ready overlay values.
// No DOM, no I/O — works in the browser (window.CricOverlay) and in Node (require).

(function (root) {
  function oversStr(legalBalls) {
    return Math.floor(legalBalls / 6) + '.' + (legalBalls % 6);
  }
  function round2(v) {
    return Math.round(v * 100) / 100;
  }

  // Symbols for the balls bowled in the current over (since the last over boundary).
  // Right after an over completes, shows that completed over until the next ball.
  function currentOverSymbols(state) {
    const L = state.legalBalls;
    const target = L > 0 && L % 6 === 0 ? 6 : L % 6; // legal balls in the shown over
    if (target === 0) return [];
    const out = [];
    let legal = 0;
    for (let i = state.deliveries.length - 1; i >= 0; i--) {
      const d = state.deliveries[i];
      const isLegal = d.outcome === 'runs' || d.outcome === 'bye' || d.outcome === 'legbye';
      out.unshift(symbol(d));
      if (isLegal) legal++;
      if (legal === target) break; // reached the first legal ball of this over
    }
    return out;
  }

  function symbol(d) {
    const w = d.wicket ? 'W' : '';
    switch (d.outcome) {
      case 'runs':
        return d.wicket ? (d.runs > 0 ? d.runs + '+W' : 'W') : String(d.runs);
      case 'wide':
        return 'wd' + (d.runs > 1 ? d.runs : '');
      case 'noball':
        return 'nb' + (d.runs > 0 ? d.runs : '') + w;
      case 'bye':
        return d.runs + 'b';
      case 'legbye':
        return d.runs + 'lb';
      default:
        return '?';
    }
  }

  function find(list, id) {
    for (const x of list) if (x.playerId === id) return x;
    return null;
  }

  function formatScore(state) {
    const striker = find(state.batters, state.strikerId);
    const nonStriker = find(state.batters, state.nonStrikerId);
    const bowler = find(state.bowlers, state.bowlerId);
    const crr = state.legalBalls > 0 ? round2(state.totalRuns / (state.legalBalls / 6)) : 0;

    let required = null;
    const target = state.config && state.config.target;
    if (target != null) {
      const need = target - state.totalRuns;
      const ballsLeft = state.config.maxOvers * 6 - state.legalBalls;
      required = {
        runs: need,
        balls: ballsLeft,
        rrr: ballsLeft > 0 && need > 0 ? round2(need / (ballsLeft / 6)) : 0,
      };
    }

    return {
      score: state.totalRuns + '/' + state.wickets,
      overs: oversStr(state.legalBalls),
      maxOvers: state.config ? state.config.maxOvers : null,
      crr: crr,
      freeHit: !!state.freeHit,
      status: state.status,
      striker: striker && {
        name: striker.name,
        runs: striker.runs,
        balls: striker.balls,
        onStrike: true,
      },
      nonStriker: nonStriker && {
        name: nonStriker.name,
        runs: nonStriker.runs,
        balls: nonStriker.balls,
        onStrike: false,
      },
      bowler: bowler && {
        name: bowler.name,
        figures:
          Math.floor(bowler.legalBalls / 6) +
          '.' +
          (bowler.legalBalls % 6) +
          '-' +
          bowler.maidens +
          '-' +
          bowler.runs +
          '-' +
          bowler.wickets,
      },
      thisOver: currentOverSymbols(state),
      required: required,
    };
  }

  // Full scorecard projection for the public page (all batters, bowlers, FoW).
  function formatFullCard(state) {
    const header = formatScore(state);
    const nameById = {};
    for (const b of state.batters) nameById[b.playerId] = b.name;

    const batting = state.batters.map((b) => ({
      name: b.name,
      runs: b.runs,
      balls: b.balls,
      fours: b.fours,
      sixes: b.sixes,
      strikeRate: b.strikeRate,
      out: b.out,
      howOut: b.out ? (b.howOut || 'out') : null,
      onStrike: !b.out && b.playerId === state.strikerId,
      notOut: !b.out && (b.playerId === state.strikerId || b.playerId === state.nonStrikerId),
    }));

    const bowling = state.bowlers.map((b) => ({
      name: b.name,
      overs: Math.floor(b.legalBalls / 6) + '.' + (b.legalBalls % 6),
      maidens: b.maidens,
      runs: b.runs,
      wickets: b.wickets,
      economy: b.economy,
    }));

    const fallOfWickets = state.fallOfWickets.map((f) => ({
      wicket: f.wicketNumber,
      score: f.score,
      overs: f.overs,
      batter: nameById[f.batterOutId] || f.batterOutId,
    }));

    let result = '';
    if (state.status === 'all_out') result = 'All out';
    else if (state.status === 'overs_complete') result = 'Innings complete';
    else if (state.status === 'target_reached') result = 'Target reached';

    return { header, batting, bowling, extras: state.extras, fallOfWickets, result, status: state.status };
  }

  const api = { formatScore, formatFullCard, symbol, oversStr };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.CricOverlay = api;
})(typeof window !== 'undefined' ? window : globalThis);
