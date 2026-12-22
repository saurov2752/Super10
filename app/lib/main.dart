import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/team_repository.dart';
import 'features/auth/auth_controller.dart';
import 'l10n/app_lang.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final auth = AuthController();
  final teams = TeamRepository();
  final locale = LocaleController();
  await auth.restore();
  await teams.load();
  await locale.restore();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: teams),
        ChangeNotifierProvider.value(value: locale),
      ],
      child: const CricPulseApp(),
    ),
  );
}
