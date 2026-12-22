import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data/models.dart';
import '../../engine/engine.dart' as eng;
import '../../engine/models.dart';
import 'scoring_screen.dart';

/// Orchestrates a full match: 1st innings → innings break → 2nd innings (chase) → result.
class MatchScreen extends StatefulWidget {
  final MatchSetup setup;
  const MatchScreen({super.key, required this.setup});

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

enum _Phase { innings1, breakSetup, innings2, result }

class _MatchScreenState extends State<MatchScreen> {
  _Phase _phase = _Phase.innings1;
  InningsState? _inn1;
  InningsState? _inn2;
  InningsOpen? _inn2Open;

  MatchSetup get s => widget.setup;

  InningsConfig _config(Team batting, Team bowling, {int? target}) => InningsConfig(
        maxOvers: s.overs,
        battingOrder: batting.players.map((p) => PlayerRef(p.id, p.name)).toList(),
        bowlers: bowling.players.map((p) => PlayerRef(p.id, p.name)).toList(),
        target: target,
      );

  @override
  Widget build(BuildContext context) {
    switch (_phase) {
      case _Phase.innings1:
        return ScoringScreen(
          key: const ValueKey('inn1'),
          config: _config(s.battingFirst, s.bowlingFirst),
          open: InningsOpen(
              strikerId: s.strikerId,
              nonStrikerId: s.nonStrikerId,
              bowlerId: s.bowlerId),
          inningsNumber: 1,
          battingTeamName: s.battingFirst.name,
          onComplete: (st) => setState(() {
            _inn1 = st;
            _phase = _Phase.breakSetup;
          }),
        );
      case _Phase.breakSetup:
        return _InningsBreak(
          setup: s,
          innings1: _inn1!,
          onStart: (open) => setState(() {
            _inn2Open = open;
            _phase = _Phase.innings2;
          }),
        );
      case _Phase.innings2:
        return ScoringScreen(
          key: const ValueKey('inn2'),
          config: _config(s.bowlingFirst, s.battingFirst, target: _inn1!.totalRuns + 1),
          open: _inn2Open!,
          inningsNumber: 2,
          battingTeamName: s.bowlingFirst.name,
          onComplete: (st) => setState(() {
            _inn2 = st;
            _phase = _Phase.result;
          }),
        );
      case _Phase.result:
        return _ResultView(setup: s, innings1: _inn1!, innings2: _inn2!);
    }
  }
}

// ---- innings break: summary + pick 2nd-innings openers ----

class _InningsBreak extends StatefulWidget {
  final MatchSetup setup;
  final InningsState innings1;
  final void Function(InningsOpen open) onStart;
  const _InningsBreak(
      {required this.setup, required this.innings1, required this.onStart});

  @override
  State<_InningsBreak> createState() => _InningsBreakState();
}

class _InningsBreakState extends State<_InningsBreak> {
  String? strikerId;
  String? nonStrikerId;
  String? bowlerId;

  @override
  Widget build(BuildContext context) {
    final s = widget.setup;
    final batting = s.bowlingFirst; // bats second
    final bowling = s.battingFirst; // bowls second
    final target = widget.innings1.totalRuns + 1;

    return Scaffold(
      appBar: AppBar(title: const Text('Innings break')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${s.battingFirst.name} — 1st innings',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(
                    '${widget.innings1.totalRuns}/${widget.innings1.wickets}  '
                    '(${eng.oversDisplay(widget.innings1)} ov)',
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text('${batting.name} need $target to win',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 20),
          Text('Openers (${batting.name})',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          _playerDropdown('Striker', strikerId, batting,
              (v) => setState(() => strikerId = v)),
          const SizedBox(height: 12),
          _playerDropdown('Non-striker', nonStrikerId, batting,
              (v) => setState(() => nonStrikerId = v)),
          const SizedBox(height: 20),
          Text('Opening bowler (${bowling.name})',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          _playerDropdown('Opening bowler', bowlerId, bowling,
              (v) => setState(() => bowlerId = v)),
          const SizedBox(height: 28),
          FilledButton.icon(
            onPressed: _start,
            icon: const Icon(Icons.play_arrow),
            label: const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text('Start 2nd innings'),
            ),
          ),
        ],
      ),
    );
  }

  void _start() {
    if (strikerId == null || nonStrikerId == null || bowlerId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pick both openers and the bowler')));
      return;
    }
    if (strikerId == nonStrikerId) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Striker and non-striker must differ')));
      return;
    }
    widget.onStart(InningsOpen(
      strikerId: strikerId!,
      nonStrikerId: nonStrikerId!,
      bowlerId: bowlerId!,
    ));
  }

  Widget _playerDropdown(
      String label, String? value, Team team, ValueChanged<String?> onChanged) {
    return DropdownButtonFormField<String>(
      value: value,
      decoration:
          InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: [
        for (final p in team.players)
          DropdownMenuItem(value: p.id, child: Text(p.name)),
      ],
      onChanged: onChanged,
    );
  }
}

// ---- result + full scorecard ----

class _ResultView extends StatelessWidget {
  final MatchSetup setup;
  final InningsState innings1;
  final InningsState innings2;
  const _ResultView(
      {required this.setup, required this.innings1, required this.innings2});

  String _resultText() {
    final t1 = innings1.totalRuns;
    final t2 = innings2.totalRuns;
    final battingSecond = setup.bowlingFirst;
    final battingFirst = setup.battingFirst;
    if (t2 > t1) {
      final wktsLeft = (battingSecond.players.length - 1) - innings2.wickets;
      return '${battingSecond.name} won by $wktsLeft wicket${wktsLeft == 1 ? '' : 's'}';
    } else if (t2 == t1) {
      return 'Match tied';
    } else {
      final by = t1 - t2;
      return '${battingFirst.name} won by $by run${by == 1 ? '' : 's'}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Match result'), automaticallyImplyLeading: false),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [cs.primary, cs.secondary]),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                Text('RESULT',
                    style: TextStyle(
                        color: cs.onPrimary.withOpacity(0.85),
                        letterSpacing: 2,
                        fontSize: 13)),
                const SizedBox(height: 8),
                Text(_resultText(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: cs.onPrimary,
                        fontSize: 24,
                        fontWeight: FontWeight.w800)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _inningsCard(context, '${setup.battingFirst.name} — 1st innings', innings1),
          const SizedBox(height: 12),
          _inningsCard(context, '${setup.bowlingFirst.name} — 2nd innings', innings2),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => context.go('/home'),
            icon: const Icon(Icons.home),
            label: const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text('Done'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _inningsCard(BuildContext context, String title, InningsState inn) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 2),
            Text('${inn.totalRuns}/${inn.wickets}  (${eng.oversDisplay(inn)} ov)',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const Divider(height: 20),
            Text('Batting', style: small?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            for (final b in inn.batters) _batRow(context, b),
            const SizedBox(height: 10),
            Text('Bowling', style: small?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            for (final w in inn.bowlers) _bowlRow(context, w),
            const SizedBox(height: 8),
            Text(
              'Extras ${inn.extras.total} '
              '(wd ${inn.extras.wides}, nb ${inn.extras.noballs}, '
              'b ${inn.extras.byes}, lb ${inn.extras.legbyes})',
              style: small,
            ),
            if (inn.fallOfWickets.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'FoW: ${inn.fallOfWickets.map((f) => '${f.score}-${f.wicketNumber}').join('  ')}',
                style: small,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _batRow(BuildContext context, BatterCard b) {
    final status = b.out ? (b.howOut ?? 'out') : 'not out';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(
                  text: b.name,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              TextSpan(
                  text: '  $status',
                  style: Theme.of(context).textTheme.bodySmall),
            ])),
          ),
          Text('${b.runs} (${b.balls})'),
          const SizedBox(width: 12),
          SizedBox(
              width: 70,
              child: Text('4s ${b.fours} 6s ${b.sixes}',
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.bodySmall)),
        ],
      ),
    );
  }

  Widget _bowlRow(BuildContext context, BowlerCard w) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(w.name)),
          Text('${w.legalBalls ~/ 6}.${w.legalBalls % 6}-${w.maidens}-${w.runs}-${w.wickets}'),
          const SizedBox(width: 12),
          SizedBox(
              width: 56,
              child: Text('ec ${w.economy}',
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.bodySmall)),
        ],
      ),
    );
  }
}
