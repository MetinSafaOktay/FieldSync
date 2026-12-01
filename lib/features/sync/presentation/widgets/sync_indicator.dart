import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes.dart';
import '../../../../core/l10n/date_formatting.dart';
import '../../../../core/l10n/l10n.dart';
import '../cubit/sync_cubit.dart';

/// App bar action showing the sync state; tap to sync now.
class SyncIndicator extends StatelessWidget {
  const SyncIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<SyncCubit, SyncState>(
      builder: (context, state) {
        final last = state.lastSyncedAt;
        final lastText = last == null
            ? l10n.neverSynced
            : l10n.lastSynced(context.formatTime(last));

        final (Widget icon, String tooltip) = switch (state.status) {
          SyncStatus.syncing => (
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            l10n.syncing,
          ),
          SyncStatus.failed => (
            Icon(
              state.isOfflineError
                  ? Icons.cloud_off_outlined
                  : Icons.sync_problem_outlined,
              color: Theme.of(context).colorScheme.error,
            ),
            '${state.isOfflineError ? l10n.offline : l10n.syncFailed}\n$lastText',
          ),
          SyncStatus.idle => (const Icon(Icons.cloud_done_outlined), lastText),
        };

        final badge = state.needsAttention > 0
            ? state.needsAttention
            : state.pending;
        final details = [
          tooltip,
          if (state.pending > 0) l10n.pendingChanges(state.pending),
          if (state.needsAttention > 0)
            l10n.changesNeedAttention(state.needsAttention),
        ].join('\n');

        return IconButton(
          tooltip: details,
          icon: Badge(
            isLabelVisible: badge > 0,
            backgroundColor: state.needsAttention > 0
                ? Theme.of(context).colorScheme.error
                : Theme.of(context).colorScheme.tertiary,
            label: Text('$badge'),
            child: icon,
          ),
          // With unresolved issues the badge leads to them; syncing again
          // would not change anything until the technician decides.
          onPressed: state.needsAttention > 0
              ? () => context.push(Routes.syncIssues)
              : state.status == SyncStatus.syncing
              ? null
              : () => context.read<SyncCubit>().syncNow(),
        );
      },
    );
  }
}
