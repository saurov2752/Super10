import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../auth/auth_controller.dart';
import '../../data/team_repository.dart';
import '../../l10n/app_lang.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final teams = context.watch<TeamRepository>();
    final l = context.watch<LocaleController>();
    final canScore = teams.teams.length >= 2 &&
        teams.teams.where((t) => t.players.length >= 2).length >= 2;

    return Scaffold(
      appBar: AppBar(title: const Text('Super10')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('${l.t('Hi', 'হ্যালো')} ${auth.user?.name ?? ''} 👋',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          _Tile(
            icon: Icons.sports_cricket,
            title: l.t('Start a match', 'ম্যাচ শুরু করুন'),
            subtitle: canScore
                ? l.t('Pick two teams, toss, and score',
                    'দুই দল বাছুন, টস, আর স্কোর করুন')
                : l.t('Add at least two teams (2+ players each) first',
                    'আগে অন্তত দুটি দল যোগ করুন (প্রতিটিতে ২+ খেলোয়াড়)'),
            enabled: canScore,
            onTap: () => context.push('/match/new'),
          ),
          _Tile(
            icon: Icons.groups,
            title: l.t('Teams & players', 'দল ও খেলোয়াড়'),
            subtitle: l.t('${teams.teams.length} team(s) saved',
                '${teams.teams.length} টি দল সেভ করা আছে'),
            onTap: () => context.push('/teams'),
          ),
          _Tile(
            icon: Icons.emoji_events_outlined,
            title: l.t('Tournaments', 'টুর্নামেন্ট'),
            subtitle: l.t('Coming soon', 'শীঘ্রই আসছে'),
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
