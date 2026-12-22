import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../auth/auth_controller.dart';
import '../../l10n/app_lang.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleController>();
    final auth = context.read<AuthController>();
    return Scaffold(
      appBar: AppBar(title: Text(l.t('More', 'আরও'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset('assets/logo.png',
                    width: 56, height: 56, fit: BoxFit.cover),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Super10',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    Text(
                        l.t('Cricket scoring & streaming',
                            'ক্রিকেট স্কোরিং ও স্ট্রিমিং'),
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Text(l.t('Language', 'ভাষা'),
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          SegmentedButton<AppLang>(
            segments: const [
              ButtonSegment(value: AppLang.en, label: Text('English')),
              ButtonSegment(value: AppLang.bn, label: Text('বাংলা')),
            ],
            selected: {l.lang},
            onSelectionChanged: (s) => l.set(s.first),
          ),
          const SizedBox(height: 24),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(l.t('Sign out', 'সাইন আউট')),
            onTap: () => auth.signOut(),
          ),
        ],
      ),
    );
  }
}
