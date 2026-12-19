import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/team_repository.dart';

class MatchSetupScreen extends StatefulWidget {
  const MatchSetupScreen({super.key});
  @override
  State<MatchSetupScreen> createState() => _MatchSetupScreenState();
}

class _MatchSetupScreenState extends State<MatchSetupScreen> {
  String? teamAId;
  String? teamBId;
  int overs = 6;
  String? tossWinnerId;
  TossDecision? decision;
  String? strikerId;
  String? nonStrikerId;
  String? bowlerId;

  List<Team> get _eligible => context
      .read<TeamRepository>()
      .teams
      .where((t) => t.players.length >= 2)
      .toList();

  Team? get _teamA =>
      teamAId == null ? null : context.read<TeamRepository>().byId(teamAId!);
  Team? get _teamB =>
      teamBId == null ? null : context.read<TeamRepository>().byId(teamBId!);

  Team? get _battingFirst {
    final a = _teamA, b = _teamB;
    if (a == null || b == null || tossWinnerId == null || decision == null) {
      return null;
    }
    final winner = tossWinnerId == a.id ? a : b;
    final loser = tossWinnerId == a.id ? b : a;
    return decision == TossDecision.bat ? winner : loser;
  }

  Team? get _bowlingFirst {
    final bf = _battingFirst;
    if (bf == null) return null;
    return bf.id == _teamA!.id ? _teamB : _teamA;
  }

  String? _validate() {
    if (teamAId == null || teamBId == null) return 'Pick both teams';
    if (teamAId == teamBId) return 'Teams must be different';
    if (overs < 1) return 'Overs must be at least 1';
    if (tossWinnerId == null || decision == null) return 'Complete the toss';
    if (strikerId == null || nonStrikerId == null || bowlerId == null) {
      return 'Pick the two openers and the opening bowler';
    }
    if (strikerId == nonStrikerId) return 'Striker and non-striker must differ';
    return null;
  }

  void _start() {
    final err = _validate();
    if (err != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    final setup = MatchSetup(
      teamA: _teamA!,
      teamB: _teamB!,
      overs: overs,
      tossWinnerTeamId: tossWinnerId!,
      tossDecision: decision!,
      strikerId: strikerId!,
      nonStrikerId: nonStrikerId!,
      bowlerId: bowlerId!,
    );
    context.push('/score', extra: setup);
  }

  @override
  Widget build(BuildContext context) {
    final teams = _eligible;
    final bf = _battingFirst;
    final bowl = _bowlingFirst;

    return Scaffold(
      appBar: AppBar(title: const Text('New match')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _section('Teams'),
          _teamDropdown('Team A', teamAId, teams, (v) => setState(() {
                teamAId = v;
                _resetToss();
              })),
          const SizedBox(height: 12),
          _teamDropdown('Team B', teamBId, teams, (v) => setState(() {
                teamBId = v;
                _resetToss();
              })),
          const SizedBox(height: 20),
          _section('Overs'),
          Row(
            children: [
              IconButton.filledTonal(
                onPressed: overs > 1 ? () => setState(() => overs--) : null,
                icon: const Icon(Icons.remove),
              ),
              Expanded(
                child: Center(
                  child: Text('$overs overs',
                      style: Theme.of(context).textTheme.titleLarge),
                ),
              ),
              IconButton.filledTonal(
                onPressed: () => setState(() => overs++),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_teamA != null && _teamB != null && teamAId != teamBId) ...[
            _section('Toss'),
            Text('Who won the toss?',
                style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: _teamA!.id, label: Text(_teamA!.name)),
                ButtonSegment(value: _teamB!.id, label: Text(_teamB!.name)),
              ],
              selected: tossWinnerId == null ? {} : {tossWinnerId!},
              emptySelectionAllowed: true,
              onSelectionChanged: (s) => setState(() {
                tossWinnerId = s.isEmpty ? null : s.first;
                _resetOpeners();
              }),
            ),
            const SizedBox(height: 12),
            Text('Elected to',
                style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 8),
            SegmentedButton<TossDecision>(
              segments: const [
                ButtonSegment(value: TossDecision.bat, label: Text('Bat')),
                ButtonSegment(value: TossDecision.bowl, label: Text('Bowl')),
              ],
              selected: decision == null ? {} : {decision!},
              emptySelectionAllowed: true,
              onSelectionChanged: (s) => setState(() {
                decision = s.isEmpty ? null : s.first;
                _resetOpeners();
              }),
            ),
          ],
          const SizedBox(height: 20),
          if (bf != null && bowl != null) ...[
            _section('Openers'),
            Text('${bf.name} batting',
                style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            _playerDropdown('Striker', strikerId, bf, (v) => setState(() => strikerId = v)),
            const SizedBox(height: 12),
            _playerDropdown('Non-striker', nonStrikerId, bf, (v) => setState(() => nonStrikerId = v)),
            const SizedBox(height: 12),
            Text('${bowl.name} bowling',
                style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            _playerDropdown('Opening bowler', bowlerId, bowl, (v) => setState(() => bowlerId = v)),
          ],
          const SizedBox(height: 28),
          FilledButton.icon(
            onPressed: _start,
            icon: const Icon(Icons.play_arrow),
            label: const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text('Start scoring'),
            ),
          ),
        ],
      ),
    );
  }

  void _resetToss() {
    tossWinnerId = null;
    decision = null;
    _resetOpeners();
  }

  void _resetOpeners() {
    strikerId = null;
    nonStrikerId = null;
    bowlerId = null;
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _teamDropdown(String label, String? value, List<Team> teams,
      ValueChanged<String?> onChanged) {
    return DropdownButtonFormField<String>(
      value: value,
      decoration:
          InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: [
        for (final t in teams)
          DropdownMenuItem(value: t.id, child: Text(t.name)),
      ],
      onChanged: onChanged,
    );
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
