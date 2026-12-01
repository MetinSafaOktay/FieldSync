import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/bidi.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';
import '../../../sync/presentation/cubit/sync_cubit.dart';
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
          const Divider(height: 32),
          const _AccountSection(),
        ],
      ),
    );
  }
}

class _AccountSection extends StatelessWidget {
  const _AccountSection();

  Future<void> _confirmSignOut(BuildContext context) async {
    final l10n = context.l10n;
    final unsent = context.read<SyncCubit>().state.pending;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.signOut),
        content: Text(
          unsent > 0
              ? '${l10n.signOutUnsentWarning(unsent)}\n\n${l10n.signOutConfirm}'
              : l10n.signOutConfirm,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.signOut),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await context.read<AuthCubit>().signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final email = context.select((AuthCubit c) => c.state.user?.email);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
          child: Text(
            l10n.accountSection,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        if (email != null)
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(email.isolatedLtr),
          ),
        ListTile(
          leading: const Icon(Icons.logout),
          title: Text(l10n.signOut),
          onTap: () => _confirmSignOut(context),
        ),
      ],
    );
  }
}
