import 'package:flutter/material.dart';

import '../../../../core/l10n/bidi.dart';
import '../../../../core/l10n/date_formatting.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../sync/presentation/widgets/pending_sync_icon.dart';
import '../../domain/entities/work_order.dart';
import 'status_chip.dart';
import 'work_order_labels.dart';

class WorkOrderTile extends StatelessWidget {
  const WorkOrderTile({
    required this.workOrder,
    required this.onTap,
    super.key,
  });

  final WorkOrder workOrder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final w = workOrder;
    final start = w.scheduledStart;

    return Card(
      margin: const EdgeInsetsDirectional.symmetric(
        horizontal: 16,
        vertical: 6,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                label: w.priority.label(l10n),
                child: Container(
                  width: 4,
                  color: w.priority.color(theme.colorScheme),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            w.number,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const Spacer(),
                          if (w.hasSyncIssue) ...[
                            Icon(
                              Icons.sync_problem,
                              size: 18,
                              color: theme.colorScheme.error,
                              semanticLabel: l10n.syncIssuesTitle,
                            ),
                            const SizedBox(width: 8),
                          ] else if (w.hasPendingChanges) ...[
                            const PendingSyncIcon(),
                            const SizedBox(width: 8),
                          ],
                          StatusChip(w.status),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        w.title.isolated,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        w.customer.name.isolated,
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 16,
                        runSpacing: 4,
                        children: [
                          if (start != null)
                            _Meta(
                              icon: Icons.schedule,
                              text: context.formatSchedule(
                                start,
                                w.scheduledEnd,
                              ),
                            ),
                          if (w.checklistTotal > 0)
                            _Meta(
                              icon: Icons.checklist,
                              text: l10n.checklistProgress(
                                w.checklistDone,
                                w.checklistTotal,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
        ),
      ],
    );
  }
}
