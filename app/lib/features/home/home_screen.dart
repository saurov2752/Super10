import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../auth/auth_controller.dart';
import '../../data/team_repository.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final teams = context.watch<TeamRepository>();
    final canScore = teams.teams.length >= 2 &&
        teams.teams.where((t) => t.players.length >= 2).length >= 2;

    return Scaffold(
      appBar: AppBar(
        title: const Text('CricPulse'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => auth.signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Hi ${auth.user?.name ?? ''} 👋',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          _Tile(
            icon: Icons.sports_cricket,
            title: 'Start a match',
            subtitle: canScore
                ? 'Pick two teams, toss, and score'
                : 'Add at least two teams (2+ players each) first',
            enabled: canScore,
            onTap: () => context.push('/match/new'),
          ),
          _Tile(
            icon: Icons.groups,
            title: 'Teams & players',
            subtitle: '${teams.teams.length} team(s) saved',
            onTap: () => context.push('/teams'),
          ),
          _Tile(
            icon: Icons.emoji_events_outlined,
            title: 'Tournaments',
            subtitle: 'Coming in a later phase',
            enabled: false,
            onTap: () {},
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;
  const _Tile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon, size: 32),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        enabled: enabled,
        onTap: enabled ? onTap : null,
      ),
    );
  }
}
