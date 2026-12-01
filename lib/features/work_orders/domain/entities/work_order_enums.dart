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
