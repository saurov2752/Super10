import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/team_repository.dart';

class TeamsScreen extends StatelessWidget {
  const TeamsScreen({super.key});

  Future<void> _addTeam(BuildContext context) async {
    final name = await _promptText(context, 'New team', 'Team name');
    if (name != null && name.trim().isNotEmpty) {
      await context.read<TeamRepository>().createTeam(name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<TeamRepository>();
    return Scaffold(
      appBar: AppBar(title: const Text('Teams & players')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addTeam(context),
        icon: const Icon(Icons.add),
        label: const Text('Team'),
      ),
      body: repo.teams.isEmpty
          ? const Center(child: Text('No teams yet. Add one to begin.'))
          : ListView(
              children: [
                for (final team in repo.teams)
                  _TeamCard(team: team),
                const SizedBox(height: 80),
              ],
            ),
    );
  }
}

class _TeamCard extends StatelessWidget {
  final Team team;
  const _TeamCard({required this.team});

  @override
  Widget build(BuildContext context) {
    final repo = context.read<TeamRepository>();
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ExpansionTile(
        title: Text(team.name),
        subtitle: Text('${team.players.length} player(s)'),
        children: [
          for (final p in team.players)
            ListTile(
              dense: true,
              leading: const Icon(Icons.person_outline),
              title: Text(p.name),
              trailing: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => repo.removePlayer(team.id, p.id),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('Add player'),
                  onPressed: () async {
                    final n =
                        await _promptText(context, 'Add player', 'Player name');
                    if (n != null && n.trim().isNotEmpty) {
                      await repo.addPlayer(team.id, n);
                    }
                  },
                ),
                const Spacer(),
                TextButton.icon(
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete team'),
                  onPressed: () => repo.deleteTeam(team.id),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<String?> _promptText(
    BuildContext context, String title, String label) async {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: InputDecoration(labelText: label),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Save')),
      ],
    ),
  );
}
