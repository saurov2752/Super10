import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../home/home_screen.dart';
import '../teams/teams_screen.dart';
import 'more_screen.dart';
import '../../l10n/app_lang.dart';

/// Bottom-navigation shell: Home, Teams, More.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  static const _tabs = [HomeScreen(), TeamsScreen(), MoreScreen()];

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleController>();
    return Scaffold(
      body: IndexedStack(index: _index, children: _tabs),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home),
            label: l.t('Home', 'হোম'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.groups_outlined),
            selectedIcon: const Icon(Icons.groups),
            label: l.t('Teams', 'দল'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.more_horiz),
            label: l.t('More', 'আরও'),
          ),
        ],
      ),
    );
  }
}
