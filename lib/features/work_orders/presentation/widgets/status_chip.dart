import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../domain/entities/work_order_enums.dart';
import 'work_order_labels.dart';

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final WorkOrderStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = switch (status) {
      WorkOrderStatus.assigned => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      WorkOrderStatus.enRoute || WorkOrderStatus.inProgress => (
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      WorkOrderStatus.completed => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      WorkOrderStatus.cancelled => (
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 8,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(
            status.label(context.l10n),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg),
          ),
        ],
      ),
    );
  }
}
