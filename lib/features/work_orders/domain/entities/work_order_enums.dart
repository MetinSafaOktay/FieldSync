/// Values mirror the Postgres enums in `supabase/migrations`.
enum WorkOrderStatus {
  assigned('assigned'),
  enRoute('en_route'),
  inProgress('in_progress'),
  completed('completed'),
  cancelled('cancelled');

  const WorkOrderStatus(this.wire);

  /// Value used by the server.
  final String wire;

  bool get isClosed => this == completed || this == cancelled;

  /// The next step a technician can take, mirroring the server's
  /// `is_valid_technician_transition`. Null when nothing is left to do.
  WorkOrderStatus? get next => switch (this) {
    assigned => enRoute,
    enRoute => inProgress,
    inProgress => completed,
    completed || cancelled => null,
  };

  /// Whether a technician may move a work order from [from] to [to] in one
  /// step, exactly like the server's `is_valid_technician_transition`.
  static bool canTechnicianMove(WorkOrderStatus from, WorkOrderStatus to) =>
      from == to ||
      (from == assigned && (to == enRoute || to == inProgress)) ||
      (from == enRoute && to == inProgress) ||
      (from == inProgress && to == completed);

  static WorkOrderStatus fromWire(String value) =>
      values.firstWhere((s) => s.wire == value);
}

enum WorkOrderPriority {
  low,
  normal,
  high,
  urgent;

  static WorkOrderPriority fromWire(String value) => values.byName(value);
}

enum AttachmentKind {
  photo,
  signature;

  static AttachmentKind fromWire(String value) => values.byName(value);
}
