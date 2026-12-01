import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../domain/entities/work_order_enums.dart';

extension WorkOrderStatusL10n on WorkOrderStatus {
  String label(AppLocalizations l10n) => switch (this) {
    WorkOrderStatus.assigned => l10n.statusAssigned,
    WorkOrderStatus.enRoute => l10n.statusEnRoute,
    WorkOrderStatus.inProgress => l10n.statusInProgress,
    WorkOrderStatus.completed => l10n.statusCompleted,
    WorkOrderStatus.cancelled => l10n.statusCancelled,
  };

  IconData get icon => switch (this) {
    WorkOrderStatus.assigned => Icons.assignment_outlined,
    WorkOrderStatus.enRoute => Icons.directions_car_outlined,
    WorkOrderStatus.inProgress => Icons.build_outlined,
    WorkOrderStatus.completed => Icons.check_circle_outline,
    WorkOrderStatus.cancelled => Icons.cancel_outlined,
  };
}

extension WorkOrderPriorityL10n on WorkOrderPriority {
  String label(AppLocalizations l10n) => switch (this) {
    WorkOrderPriority.low => l10n.priorityLow,
    WorkOrderPriority.normal => l10n.priorityNormal,
    WorkOrderPriority.high => l10n.priorityHigh,
    WorkOrderPriority.urgent => l10n.priorityUrgent,
  };

  Color color(ColorScheme scheme) => switch (this) {
    WorkOrderPriority.low => scheme.outline,
    WorkOrderPriority.normal => scheme.primary,
    WorkOrderPriority.high => Colors.orange.shade700,
    WorkOrderPriority.urgent => scheme.error,
  };
}
