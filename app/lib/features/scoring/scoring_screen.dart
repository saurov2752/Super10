import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/api_client.dart';
import '../../data/backend_config.dart';
import '../../data/live_sync.dart';
import '../auth/auth_controller.dart';
import '../../engine/engine.dart' as eng;
import '../../engine/models.dart';

// Step 4 — polished scoring screen.
// Input model: an optional "extra" modifier (WD/NB/B/LB) arms the next run tap, so
// one or two taps score any delivery, including extras with runs. The engine stays
// authoritative; every applied delivery is mirrored to the backend (overlay + scorecard).
class ScoringScreen extends StatefulWidget {
  final MatchSetup setup;
  const ScoringScreen({super.key, required this.setup});

  @override
  State<ScoringScreen> createState() => _ScoringScreenState();
}

// which extra modifier is armed for the next run tap
enum _Mod { runs, wide, noball, bye, legbye }

class _ScoringScreenState extends State<ScoringScreen> {
  late InningsState state;
  late final Map<String, String> _names;
  late final InningsConfig _config;
  late final InningsOpen _open;

  _Mod _mod = _Mod.runs;

  final List<String> _commentary = [];

  // transient boundary / wicket flash
  String? _flashText;
  Color _flashColor = Colors.transparent;
  bool _flashOn = false;
  Timer? _flashTimer;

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
    _flashTimer?.cancel();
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

  // ---- applying deliveries ----

  Future<void> _apply(Delivery d) async {
    var delivery = d;
    if (state.needNewBowler && delivery.bowlerId == null) {
      final b = await _pickBowler();
      if (b == null) return;
      delivery = _withBowler(delivery, b);
    }
    final pre = state;
    final r = eng.scoreBall(state, delivery);
    if (!r.ok) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(r.error ?? 'rejected')));
      }
      return;
    }
    final line = _commentaryLine(pre, r.state, delivery);
    setState(() {
      state = r.state;
      _mod = _Mod.runs;
      _commentary.add(line);
    });
    _feedback(delivery);
    _sync?.sendBall(delivery);
    if (state.status != InningsResultKind.inProgress && mounted) {
      _showInningsOver();
    }
  }

  // haptics + a transient FOUR / SIX / WICKET flash
  void _feedback(Delivery d) {
    if (d.wicket != null) {
      HapticFeedback.heavyImpact();
      _flash('WICKET', const Color(0xFFEF4444));
    } else if (d.outcome == Outcome.runs && d.runs == 6) {
      HapticFeedback.mediumImpact();
      _flash('SIX', const Color(0xFF8B5CF6));
    } else if (d.outcome == Outcome.runs && d.runs == 4) {
      HapticFeedback.mediumImpact();
      _flash('FOUR', const Color(0xFF3B82F6));
    } else {
      HapticFeedback.lightImpact();
    }
  }

  void _flash(String text, Color color) {
    _flashTimer?.cancel();
    setState(() {
      _flashText = text;
      _flashColor = color;
      _flashOn = true;
    });
    _flashTimer = Timer(const Duration(milliseconds: 1000), () {
      if (mounted) setState(() => _flashOn = false);
    });
  }

  String _commentaryLine(InningsState pre, InningsState post, Delivery d) {
    final over = eng.oversDisplay(post);
    final bowler = _n(pre.bowlerId);
    final striker = _n(pre.strikerId);
    String desc;
    if (d.wicket != null) {
      desc = 'OUT (${d.wicket!.type.name})';
    } else {
      switch (d.outcome) {
        case Outcome.runs:
          desc = d.runs == 0
              ? 'no run'
              : d.runs == 4
                  ? 'FOUR'
                  : d.runs == 6
                      ? 'SIX'
                      : '${d.runs} run${d.runs > 1 ? 's' : ''}';
          break;
        case Outcome.wide:
          desc = 'wide${d.runs > 1 ? ' +${d.runs - 1}' : ''}';
          break;
        case Outcome.noball:
          desc = 'no-ball${d.runs > 0 ? ' +${d.runs}' : ''}';
          break;
        case Outcome.bye:
          desc = '${d.runs} bye${d.runs > 1 ? 's' : ''}';
          break;
        case Outcome.legbye:
          desc = '${d.runs} leg-bye${d.runs > 1 ? 's' : ''}';
          break;
      }
    }
    return '$over   $bowler to $striker: $desc';
  }

  Delivery _withBowler(Delivery d, String bowlerId) => Delivery(
        outcome: d.outcome,
        runs: d.runs,
        wicket: d.wicket,
        newBatterId: d.newBatterId,
        bowlerId: bowlerId,
      );

  // a number was tapped on the pad, with the armed modifier
  Future<void> _num(int n) {
    switch (_mod) {
      case _Mod.runs:
        return _apply(Delivery(outcome: Outcome.runs, runs: n));
      case _Mod.wide:
        return _apply(Delivery(outcome: Outcome.wide, runs: 1 + n)); // n extra run(s)
      case _Mod.noball:
        return _apply(Delivery(outcome: Outcome.noball, runs: n)); // n off the bat
      case _Mod.bye:
        return _apply(Delivery(outcome: Outcome.bye, runs: n));
      case _Mod.legbye:
        return _apply(Delivery(outcome: Outcome.legbye, runs: n));
    }
  }

  Future<void> _wicket() async {
    setState(() => _mod = _Mod.runs);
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
      setState(() {
        state = r.state;
        _mod = _Mod.runs;
        if (_commentary.isNotEmpty) _commentary.removeLast();
      });
      _sync?.sendUndo();
    }
  }

  // ---- UI ----

  @override
  Widget build(BuildContext context) {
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
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              _scoreHeader(),
              _batsmenBar(),
              _bowlerBar(),
              _partnershipBar(),
              _thisOver(),
              Expanded(child: _commentaryFeed()),
              _pad(),
            ],
          ),
          _flashOverlay(),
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
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.circle, size: 10, color: color),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        ]),
      ),
    );
  }

  Widget _scoreHeader() {
    final cs = Theme.of(context).colorScheme;
    final rr = eng.runRate(state);
    final rrr = eng.requiredRunRate(state);
    final target = state.config.target;
    return Container(
      width: double.infinity,
      color: cs.primaryContainer,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('${state.totalRuns}/${state.wickets}',
                  style: Theme.of(context)
                      .textTheme
                      .displaySmall
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('${eng.oversDisplay(state)} / ${state.config.maxOvers} ov',
                    style: Theme.of(context).textTheme.titleMedium),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('CRR $rr'),
              if (target != null && rrr != null) ...[
                const Text('   •   '),
                Text('Need ${target - state.totalRuns} off '
                    '${state.config.maxOvers * 6 - state.legalBalls} · RRR $rrr'),
              ],
              if (state.freeHit) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B),
                      borderRadius: BorderRadius.circular(6)),
                  child: const Text('FREE HIT',
                      style: TextStyle(
                          color: Color(0xFF241A02),
                          fontWeight: FontWeight.bold,
                          fontSize: 12)),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _batsmenBar() {
    final striker = _batter(state.strikerId);
    final non = _batter(state.nonStrikerId);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(
        children: [
          _batterRow(striker, true),
          const SizedBox(height: 4),
          _batterRow(non, false),
        ],
      ),
    );
  }

  BatterCard? _batter(String id) {
    for (final b in state.batters) {
      if (b.playerId == id) return b;
    }
    return null;
  }

  Widget _batterRow(BatterCard? b, bool onStrike) {
    if (b == null) return const SizedBox(height: 24);
    final style = TextStyle(
        fontWeight: onStrike ? FontWeight.w700 : FontWeight.w400,
        fontSize: 16);
    return Row(
      children: [
        SizedBox(
          width: 18,
          child: onStrike
              ? Icon(Icons.sports_cricket,
                  size: 16, color: Theme.of(context).colorScheme.primary)
              : const SizedBox.shrink(),
        ),
        Expanded(child: Text(b.name, style: style)),
        Text('${b.runs} (${b.balls})', style: style),
        const SizedBox(width: 14),
        SizedBox(
          width: 86,
          child: Text('4s ${b.fours}  6s ${b.sixes}',
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }

  Widget _bowlerBar() {
    final w = state.bowlers.where((x) => x.playerId == state.bowlerId);
    if (w.isEmpty) return const SizedBox.shrink();
    final b = w.first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          const SizedBox(width: 18, child: Icon(Icons.sports_baseball_outlined, size: 16)),
          Expanded(child: Text(b.name, style: const TextStyle(fontWeight: FontWeight.w600))),
          Text('${b.legalBalls ~/ 6}.${b.legalBalls % 6}-${b.maidens}-${b.runs}-${b.wickets}'),
        ],
      ),
    );
  }

  int get _lastWicketScore =>
      state.fallOfWickets.isEmpty ? 0 : state.fallOfWickets.last.score;

  int get _lastWicketBalls {
    if (state.fallOfWickets.isEmpty) return 0;
    final parts = state.fallOfWickets.last.overs.split('.');
    return int.parse(parts[0]) * 6 + int.parse(parts[1]);
  }

  Widget _partnershipBar() {
    final pr = state.totalRuns - _lastWicketScore;
    final pb = state.legalBalls - _lastWicketBalls;
    final last = state.fallOfWickets.isEmpty ? null : state.fallOfWickets.last;
    final small = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          Text('Partnership: $pr ($pb)', style: small),
          const Spacer(),
          if (last != null)
            Text('Last wkt: ${_n(last.batterOutId)} ${last.score}-${last.wicketNumber}',
                style: small),
        ],
      ),
    );
  }

  Widget _commentaryFeed() {
    if (_commentary.isEmpty) {
      return Center(
        child: Text('Ball-by-ball commentary appears here',
            style: Theme.of(context).textTheme.bodySmall),
      );
    }
    final lines = _commentary.reversed.toList();
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      itemCount: lines.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(lines[i], style: Theme.of(context).textTheme.bodyMedium),
      ),
    );
  }

  Widget _flashOverlay() {
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: _flashOn ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: Center(
            child: AnimatedScale(
              scale: _flashOn ? 1 : 0.7,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              child: Text(
                _flashText ?? '',
                style: TextStyle(
                  fontSize: 72,
                  fontWeight: FontWeight.w900,
                  color: _flashColor,
                  shadows: const [Shadow(blurRadius: 24, color: Colors.black38)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _thisOver() {
    final syms = _currentOverSymbols();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Text('This over', style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (syms.isEmpty)
                  Text('—', style: Theme.of(context).textTheme.bodySmall),
                for (final s in syms) _ballChip(s),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<String> _currentOverSymbols() {
    final L = state.legalBalls;
    final target = L > 0 && L % 6 == 0 ? 6 : L % 6;
    if (target == 0) return [];
    final out = <String>[];
    var legal = 0;
    for (var i = state.deliveries.length - 1; i >= 0; i--) {
      final d = state.deliveries[i];
      final isLegal = d.outcome == Outcome.runs ||
          d.outcome == Outcome.bye ||
          d.outcome == Outcome.legbye;
      out.insert(0, _symbol(d));
      if (isLegal) legal++;
      if (legal == target) break;
    }
    return out;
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

  Widget _ballChip(String s) {
    Color bg = const Color(0xFFE8EFE9);
    Color fg = const Color(0xFF0B150F);
    if (s == '4') {
      bg = const Color(0xFF3B82F6);
      fg = Colors.white;
    } else if (s == '6') {
      bg = const Color(0xFF8B5CF6);
      fg = Colors.white;
    } else if (s.contains('W')) {
      bg = const Color(0xFFEF4444);
      fg = Colors.white;
    } else if (RegExp(r'[a-z]').hasMatch(s)) {
      bg = const Color(0xFFF59E0B);
      fg = const Color(0xFF241A02);
    }
    return Container(
      constraints: const BoxConstraints(minWidth: 30),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Text(s,
          textAlign: TextAlign.center,
          style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 13)),
    );
  }

  // ---- the scoring pad ----

  Widget _pad() {
    final done = state.status != InningsResultKind.inProgress;
    return SafeArea(
      top: false,
      child: AbsorbPointer(
        absorbing: done,
        child: Opacity(
          opacity: done ? 0.4 : 1,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _modRow(),
                const SizedBox(height: 6),
                _numRow([0, 1, 2, 3]),
                _numRow([4, 5, 6]),
                Row(
                  children: [
                    _actionBtn('OUT', _wicket, danger: true),
                    _actionBtn('Undo', _undo, icon: Icons.undo),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _modRow() {
    Widget chip(String label, _Mod m) {
      final active = _mod == m;
      final cs = Theme.of(context).colorScheme;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: () => setState(() => _mod = active ? _Mod.runs : m),
              style: OutlinedButton.styleFrom(
                backgroundColor: active ? cs.secondaryContainer : null,
                side: BorderSide(
                    color: active ? cs.secondary : cs.outlineVariant,
                    width: active ? 2 : 1),
              ),
              child: Text(label,
                  style: TextStyle(
                      fontWeight: active ? FontWeight.w800 : FontWeight.w500)),
            ),
          ),
        ),
      );
    }

    return Row(children: [
      chip('WD', _Mod.wide),
      chip('NB', _Mod.noball),
      chip('BYE', _Mod.bye),
      chip('LB', _Mod.legbye),
    ]);
  }

  Widget _numRow(List<int> nums) {
    return Row(
      children: [
        for (final n in nums) _numBtn(n),
      ],
    );
  }

  Widget _numBtn(int n) {
    final isBoundary = n == 4 || n == 6;
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: SizedBox(
          height: 66,
          child: FilledButton.tonal(
            onPressed: () => _num(n),
            style: FilledButton.styleFrom(
              backgroundColor: isBoundary ? cs.primary : null,
              foregroundColor: isBoundary ? cs.onPrimary : null,
            ),
            child: Text('$n',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }

  Widget _actionBtn(String label, VoidCallback onTap,
      {bool danger = false, IconData? icon}) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: SizedBox(
          height: 52,
          child: FilledButton.tonal(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: danger ? cs.errorContainer : null,
              foregroundColor: danger ? cs.onErrorContainer : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 6)],
                Text(label,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---- pickers & dialogs ----

  Future<String?> _pickBowler() => _pickFrom(
      'Select bowler',
      state.config.bowlers.map((p) => (p.id, p.name)).toList());

  Future<String?> _pickNewBatter() =>
      _pickFrom('New batter', _yetToBat.map((id) => (id, _n(id))).toList());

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
            SelectableText(_overlayUrl ?? 'overlayToken: ${c.overlayToken}'),
            const SizedBox(height: 14),
            const Text('Public scorecard link:',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            SelectableText(_scorecardUrl ?? 'slug: ${c.publicSlug}'),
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
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
  }
}
