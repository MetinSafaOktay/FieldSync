import 'package:equatable/equatable.dart';

enum SyncIssueKind {
  /// The server row changed in a way that clashes with the local change.
  conflict,

  /// The server refused the change (not allowed or no longer possible).
  rejected,
}

/// One column the technician changed, next to what the server holds.
final class FieldDiff extends Equatable {
  const FieldDiff({required this.column, this.mine, this.server});

  /// Server column name, e.g. `status` or `is_done`.
  final String column;
  final Object? mine;
  final Object? server;

  @override
  List<Object?> get props => [column, mine, server];
}

/// A local change the server did not accept and the technician has to look at.
final class SyncIssue extends Equatable {
  const SyncIssue({
    required this.id,
    required this.kind,
    required this.table,
    required this.rowId,
    required this.diffs,
    this.workOrderId,
    this.workOrderNumber,
    this.subject,
    this.error,
    this.canKeepMine = false,
  });

  /// Outbox entry id.
  final String id;
  final SyncIssueKind kind;
  final String table;
  final String rowId;
  final String? workOrderId;
  final String? workOrderNumber;

  /// What the change was about, e.g. the checklist item label.
  final String? subject;
  final List<FieldDiff> diffs;

  /// Server message for rejected changes.
  final String? error;

  /// Whether sending the local values again could succeed. False when the
  /// server would refuse them anyway, e.g. reopening a cancelled job.
  final bool canKeepMine;

  @override
  List<Object?> get props => [
    id,
    kind,
    table,
    rowId,
    diffs,
    workOrderId,
    workOrderNumber,
    subject,
    error,
    canKeepMine,
  ];
}
