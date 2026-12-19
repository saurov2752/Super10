import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/api_client.dart';
import '../../data/backend_config.dart';
import '../../data/live_sync.dart';
import '../auth/auth_controller.dart';
import '../../engine/engine.dart' as eng;
import '../../engine/models.dart';

// NOTE: This is a functional *basic* scoring screen that proves the engine
// wiring end-to-end. The polished one-handed scoring pad is Step 4.
class ScoringScreen extends StatefulWidget {
  final MatchSetup setup;
  const ScoringScreen({super.key, required this.setup});

  @override
  State<ScoringScreen> createState() => _ScoringScreenState();
}

class _ScoringScreenState extends State<ScoringScreen> {
  late InningsState state;
  late final Map<String, String> _names;
  late final InningsConfig _config;
  late final InningsOpen _open;

  LiveSync? _sync;
  CreatedMatch? _created;
  LiveStatus _live = LiveStatus.offline;

  @override
  void initState() {
    super.initState();
    final s = widget.setup;
    final batting = s.battingFirst;
    final bowling = s.bowlingFirst;
    _names = {
      for (final p in batting.players) p.id: p.name,
      for (final p in bowling.players) p.id: p.name,
    };
    _config = InningsConfig(
      maxOvers: s.overs,
      battingOrder:
          batting.players.map((p) => PlayerRef(p.id, p.name)).toList(),
      bowlers: bowling.players.map((p) => PlayerRef(p.id, p.name)).toList(),
    );
    _open = InningsOpen(
      strikerId: s.strikerId,
      nonStrikerId: s.nonStrikerId,
      bowlerId: s.bowlerId,
    );
    state = eng.startInnings(_config, _open);
    if (BackendConfig.enabled) _goLive();
  }

  // Best-effort: register the match on the backend and start mirroring deliveries.
  // Any failure leaves the app scoring locally/offline.
  Future<void> _goLive() async {
    final user = context.read<AuthController>().user;
    if (user == null) return;
    setState(() => _live = LiveStatus.connecting);
    try {
      final api = ApiClient();
      final token = await api.login(user.email, user.name);
      final created = await api.createMatch(token, _config, _open);
      if (!mounted) return;
      final sync = LiveSync(
        matchId: created.matchId,
        auth: token,
        onStatus: (s) => mounted ? setState(() => _live = s) : null,
      );
      sync.connect();
      setState(() {
        _created = created;
        _sync = sync;
      });
    } catch (_) {
      if (mounted) setState(() => _live = LiveStatus.offline);
    }
  }

  @override
  void dispose() {
    _sync?.dispose();
    super.dispose();
  }

  String _n(String id) => _names[id] ?? id;

  List<String> get _yetToBat {
    final appeared = state.batters.map((b) => b.playerId).toSet();
    return state.config.battingOrder
        .map((p) => p.id)
        .where((id) => !appeared.contains(id))
        .toList();
  }

  Future<void> _apply(Delivery d) async {
    var delivery = d;
    // first ball of a new over needs a bowler
    if (state.needNewBowler && delivery.bowlerId == null) {
      final b = await _pickBowler();
      if (b == null) return;
      delivery = _withBowler(delivery, b);
    }
    final r = eng.scoreBall(state, delivery);
    if (!r.ok) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(r.error ?? 'rejected')));
      }
      return;
    }
    setState(() => state = r.state);
    _sync?.sendBall(delivery); // mirror to backend → overlay + scorecard
    if (state.status != InningsResultKind.inProgress && mounted) {
      _showInningsOver();
    }
  }

  Delivery _withBowler(Delivery d, String bowlerId) => Delivery(
        outcome: d.outcome,
        runs: d.runs,
        wicket: d.wicket,
        newBatterId: d.newBatterId,
        bowlerId: bowlerId,
      );

  Future<void> _runs(int r) => _apply(Delivery(outcome: Outcome.runs, runs: r));
  Future<void> _wide() => _apply(const Delivery(outcome: Outcome.wide, runs: 1));
  Future<void> _noball() =>
      _apply(const Delivery(outcome: Outcome.noball, runs: 0));
  Future<void> _bye() => _apply(const Delivery(outcome: Outcome.bye, runs: 1));
  Future<void> _legbye() =>
      _apply(const Delivery(outcome: Outcome.legbye, runs: 1));

  Future<void> _wicket() async {
    final type = await _pickWicketType();
    if (type == null) return;
    String? newBatter;
    final willContinue =
        state.wickets + 1 < state.config.battingOrder.length - 1;
    if (willContinue) {
      newBatter = await _pickNewBatter();
      if (newBatter == null) return;
    }
    await _apply(Delivery(
      outcome: Outcome.runs,
      runs: 0,
      wicket: WicketInput(type: type, who: WhoOut.striker),
      newBatterId: newBatter,
    ));
  }

  Future<void> _undo() async {
    final r = eng.undo(state);
    if (r.ok) {
      setState(() => state = r.state);
      _sync?.sendUndo();
    }
  }

  @override
  Widget build(BuildContext context) {
    final striker = state.batters.where((b) => b.playerId == state.strikerId);
    final nonStriker =
        state.batters.where((b) => b.playerId == state.nonStrikerId);
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.setup.battingFirst.name} batting'),
        actions: [
          if (BackendConfig.enabled) _liveChip(),
          if (_created != null)
            IconButton(
              tooltip: 'Share overlay / scorecard',
              onPressed: _showShare,
              icon: const Icon(Icons.share),
            ),
          IconButton(onPressed: _undo, icon: const Icon(Icons.undo)),
        ],
      ),
      body: Column(
        children: [
          _scoreHeader(),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                _batterRow(striker.isEmpty ? null : striker.first, true),
                _batterRow(nonStriker.isEmpty ? null : nonStriker.first, false),
                const SizedBox(height: 8),
                _bowlerRow(),
                const SizedBox(height: 8),
                _thisOver(),
              ],
            ),
          ),
          _pad(),
        ],
      ),
    );
  }

  Widget _scoreHeader() {
    final rr = eng.runRate(state);
    return Container(
      width: double.infinity,
      color: Theme.of(context).colorScheme.primaryContainer,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Text('${state.totalRuns}/${state.wickets}',
              style: Theme.of(context).textTheme.displaySmall),
          const SizedBox(height: 4),
          Text('${eng.oversDisplay(state)} / ${state.config.maxOvers} ov   •   CRR $rr'
              '${state.freeHit ? "   •   FREE HIT" : ""}'),
        ],
      ),
    );
  }

  Widget _batterRow(BatterCard? b, bool onStrike) {
    if (b == null) return const SizedBox.shrink();
    return ListTile(
      dense: true,
      leading: Icon(onStrike ? Icons.sports_cricket : Icons.person_outline),
      title: Text('${b.name}${onStrike ? "  *" : ""}'),
      trailing: Text('${b.runs} (${b.balls})   4s ${b.fours}  6s ${b.sixes}'),
    );
  }

  Widget _bowlerRow() {
    final w = state.bowlers.where((x) => x.playerId == state.bowlerId);
    if (w.isEmpty) return const SizedBox.shrink();
    final b = w.first;
    return ListTile(
      dense: true,
      leading: const Icon(Icons.sports_baseball_outlined),
      title: Text(b.name),
      trailing: Text(
          '${b.legalBalls ~/ 6}.${b.legalBalls % 6}-${b.maidens}-${b.runs}-${b.wickets}'),
    );
  }

  Widget _thisOver() {
    final tail = state.deliveries.length > 8
        ? state.deliveries.sublist(state.deliveries.length - 8)
        : state.deliveries;
    return Wrap(
      spacing: 6,
      children: [
        for (final d in tail)
          Chip(label: Text(_symbol(d)), visualDensity: VisualDensity.compact),
      ],
    );
  }

  String _symbol(Delivery d) {
    final w = d.wicket != null ? 'W' : '';
    switch (d.outcome) {
      case Outcome.runs:
        return d.wicket != null ? 'W' : '${d.runs}';
      case Outcome.wide:
        return 'wd${d.runs > 1 ? d.runs : ''}';
      case Outcome.noball:
        return 'nb${d.runs > 0 ? d.runs : ''}$w';
      case Outcome.bye:
        return '${d.runs}b';
      case Outcome.legbye:
        return '${d.runs}lb';
    }
  }

  Widget _pad() {
    final done = state.status != InningsResultKind.inProgress;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: AbsorbPointer(
          absorbing: done,
          child: Opacity(
            opacity: done ? 0.4 : 1,
            child: Column(
              children: [
                Row(children: [
                  for (final r in [0, 1, 2, 3])
                    _btn('$r', () => _runs(r)),
                ]),
                Row(children: [
                  _btn('4', () => _runs(4)),
                  _btn('6', () => _runs(6)),
                  _btn('Wd', _wide),
                  _btn('Nb', _noball),
                ]),
                Row(children: [
                  _btn('B', _bye),
                  _btn('Lb', _legbye),
                  _btn('OUT', _wicket, danger: true),
                  _btn('Undo', _undo),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _btn(String label, VoidCallback onTap, {bool danger = false}) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: SizedBox(
          height: 56,
          child: danger
              ? FilledButton.tonal(
                  onPressed: onTap,
                  style: FilledButton.styleFrom(
                      backgroundColor:
                          Theme.of(context).colorScheme.errorContainer),
                  child: Text(label))
              : FilledButton.tonal(onPressed: onTap, child: Text(label)),
        ),
      ),
    );
  }

  Future<String?> _pickBowler() => _pickFrom(
      'Select bowler',
      state.config.bowlers.map((p) => (p.id, p.name)).toList());

  Future<String?> _pickNewBatter() => _pickFrom(
      'New batter',
      _yetToBat.map((id) => (id, _n(id))).toList());

  Future<WicketType?> _pickWicketType() {
    return showDialog<WicketType>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('How out?'),
        children: [
          for (final t in WicketType.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, t),
              child: Text(t.name),
            ),
        ],
      ),
    );
  }

  Future<String?> _pickFrom(String title, List<(String, String)> items) {
    return showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: [
          for (final it in items)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, it.$1),
              child: Text(it.$2),
            ),
        ],
      ),
    );
  }

  Widget _liveChip() {
    final (label, color) = switch (_live) {
      LiveStatus.live => ('LIVE', Colors.redAccent),
      LiveStatus.connecting => ('SYNC', Colors.orange),
      LiveStatus.offline => ('OFF', Colors.grey),
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.circle, size: 10, color: color),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        ]),
      ),
    );
  }

  // The backend serves overlay.html / scorecard.html from its own origin, so the
  // shareable links are just the backend URL + the token/slug (no api param needed).
  String? get _overlayUrl {
    final c = _created;
    if (c == null) return null;
    final base = BackendConfig.overlayBase.isNotEmpty
        ? BackendConfig.overlayBase
        : '${BackendConfig.httpBase}/overlay.html';
    return '$base?token=${c.overlayToken}';
  }

  String? get _scorecardUrl {
    final c = _created;
    if (c == null) return null;
    final base = BackendConfig.scorecardBase.isNotEmpty
        ? BackendConfig.scorecardBase
        : '${BackendConfig.httpBase}/scorecard.html';
    return '$base?slug=${c.publicSlug}';
  }

  void _showShare() {
    final c = _created!;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Go live'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('OBS browser source (overlay):',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            SelectableText(_overlayUrl ??
                'overlayToken: ${c.overlayToken}\n(set CRIC_OVERLAY to your overlay.html URL for a full link)'),
            const SizedBox(height: 14),
            const Text('Public scorecard link:',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            SelectableText(_scorecardUrl ??
                'slug: ${c.publicSlug}\n(set CRIC_SCORECARD to your scorecard.html URL for a full link)'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  void _showInningsOver() {
    final map = {
      InningsResultKind.allOut: 'All out',
      InningsResultKind.oversComplete: 'Overs complete',
      InningsResultKind.targetReached: 'Target reached',
    };
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(map[state.status] ?? 'Innings over'),
        content: Text(
            'Final: ${state.totalRuns}/${state.wickets} in ${eng.oversDisplay(state)} overs'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
  }
}
