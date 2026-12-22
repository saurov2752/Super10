import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'data/models.dart';
import 'theme/app_theme.dart';
import 'features/auth/auth_controller.dart';
import 'features/auth/login_screen.dart';
import 'features/home/home_screen.dart';
import 'features/teams/teams_screen.dart';
import 'features/match_setup/match_setup_screen.dart';
import 'features/scoring/scoring_screen.dart';

class CricPulseApp extends StatefulWidget {
  const CricPulseApp({super.key});

  @override
  State<CricPulseApp> createState() => _CricPulseAppState();
}

class _CricPulseAppState extends State<CricPulseApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthController>();
    _router = GoRouter(
      initialLocation: '/home',
      refreshListenable: auth,
      redirect: (context, state) {
        final signedIn = auth.isSignedIn;
        final loggingIn = state.matchedLocation == '/login';
        if (!signedIn) return loggingIn ? null : '/login';
        if (loggingIn) return '/home';
        return null;
      },
      routes: [
        GoRoute(path: '/login', builder: (c, s) => const LoginScreen()),
        GoRoute(path: '/home', builder: (c, s) => const HomeScreen()),
        GoRoute(path: '/teams', builder: (c, s) => const TeamsScreen()),
        GoRoute(path: '/match/new', builder: (c, s) => const MatchSetupScreen()),
        GoRoute(
          path: '/score',
          builder: (c, s) => ScoringScreen(setup: s.extra as MatchSetup),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Super10',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      routerConfig: _router,
    );
  }
}
