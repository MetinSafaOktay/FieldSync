import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/l10n/bidi.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../work_orders/domain/entities/work_order_enums.dart';
import '../../../work_orders/presentation/widgets/work_order_labels.dart';
import '../../domain/entities/sync_issue.dart';
import '../cubit/sync_issues_cubit.dart';

/// Lists local changes the server did not accept and lets the technician
/// decide what happens to each of them.
class SyncIssuesPage extends StatelessWidget {
  const SyncIssuesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<SyncIssuesCubit>(),
      child: const _SyncIssuesView(),
    );
  }
}

class _SyncIssuesView extends StatelessWidget {
  const _SyncIssuesView();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.syncIssuesTitle)),
      body: BlocBuilder<SyncIssuesCubit, SyncIssuesState>(
        builder: (context, state) {
          if (state.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.issues.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsetsDirectional.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_done_outlined,
                      size: 48,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(l10n.syncIssuesEmpty, textAlign: TextAlign.center),
                  ],
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 32),
            children: [
              Text(
                l10n.syncIssuesIntro,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              for (final issue in state.issues) _IssueCard(issue: issue),
            ],
          );
        },
      ),
    );
  }
}

class _IssueCard extends StatelessWidget {
  const _IssueCard({required this.issue});

  final SyncIssue issue;

  String _what(AppLocalizations l10n) => switch (issue.table) {
    'work_orders' => l10n.issueAboutStatus,
    'checklist_items' => l10n.issueAboutChecklist,
    'work_order_notes' => l10n.issueAboutNote,
    'attachments' => l10n.issueAboutAttachment,
    _ => issue.table,
  };

  String _rejectionReason(AppLocalizations l10n) {
    final error = issue.error ?? '';
    if (error.contains('invalid status transition')) {
      return l10n.rejectedInvalidTransition;
    }
    if (error.contains('signature required')) {
      return l10n.rejectedSignatureRequired;
    }
    if (error.startsWith('upload failed') || error == 'file not uploaded') {
      return l10n.rejectedUploadFailed;
    }
    if (error == 'not_found' || error == 'forbidden') {
      return l10n.rejectedNoAccess;
    }
    return l10n.rejectedOther;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cubit = context.read<SyncIssuesCubit>();
    final isConflict = issue.kind == SyncIssueKind.conflict;

    return Card(
      margin: const EdgeInsetsDirectional.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  isConflict ? Icons.call_split : Icons.block,
                  color: theme.colorScheme.error,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    [
                      if (issue.workOrderNumber != null) issue.workOrderNumber!,
                      _what(l10n),
                    ].join(' · '),
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Text(
                  isConflict ? l10n.issueConflict : l10n.issueRejected,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ),
            if (issue.subject != null) ...[
              const SizedBox(height: 4),
              Text(issue.subject!.isolated, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: 12),
            if (isConflict)
              _DiffTable(diffs: issue.diffs)
            else
              Text(_rejectionReason(l10n), style: theme.textTheme.bodyMedium),
            if (isConflict && !issue.canKeepMine) ...[
              const SizedBox(height: 8),
              Text(
                l10n.cannotKeepMine,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (isConflict)
                  OutlinedButton(
                    onPressed: issue.canKeepMine
                        ? () => cubit.keepMine(issue.id)
                        : null,
                    child: Text(l10n.keepMine),
                  ),
                FilledButton(
                  onPressed: () => cubit.acceptServer(issue.id),
                  child: Text(
                    isConflict ? l10n.acceptServer : l10n.discardChange,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DiffTable extends StatelessWidget {
  const _DiffTable({required this.diffs});

  final List<FieldDiff> diffs;

  String _column(AppLocalizations l10n, String column) => switch (column) {
    'status' => l10n.fieldStatus,
    'is_done' => l10n.fieldDone,
    'body' => l10n.fieldNote,
    _ => column,
  };

  String _value(AppLocalizations l10n, String column, Object? value) {
    if (value == null) return '—';
    if (column == 'status' && value is String) {
      return WorkOrderStatus.fromWire(value).label(l10n);
    }
    if (value is bool) return value ? l10n.ticked : l10n.notTicked;
    return '$value'.isolated;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final header = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Table(
      columnWidths: const {
        0: IntrinsicColumnWidth(),
        1: FlexColumnWidth(),
        2: FlexColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          children: [
            const SizedBox.shrink(),
            _Cell(Text(l10n.onThisDevice, style: header)),
            _Cell(Text(l10n.onServer, style: header)),
          ],
        ),
        for (final d in diffs)
          TableRow(
            children: [
              _Cell(Text(_column(l10n, d.column), style: header)),
              _Cell(
                Text(
                  _value(l10n, d.column, d.mine),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              _Cell(
                Text(
                  _value(l10n, d.column, d.server),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(0, 4, 12, 4),
    child: child,
  );
}
