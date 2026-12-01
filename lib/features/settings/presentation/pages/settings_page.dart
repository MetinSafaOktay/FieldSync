import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/l10n.dart';
import '../cubit/locale_cubit.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final current = context.watch<LocaleCubit>().state;

    final options = <(Locale?, String)>[
      (null, l10n.languageSystem),
      (const Locale('en'), l10n.languageEnglish),
      (const Locale('tr'), l10n.languageTurkish),
      (const Locale('ar'), l10n.languageArabic),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 8),
            child: Text(
              l10n.languageLabel,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          RadioGroup<String>(
            groupValue: current?.languageCode ?? 'system',
            onChanged: (code) => context.read<LocaleCubit>().setLocale(
              code == 'system' ? null : Locale(code!),
            ),
            child: Column(
              children: [
                for (final (locale, label) in options)
                  RadioListTile<String>(
                    value: locale?.languageCode ?? 'system',
                    title: Text(label),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
