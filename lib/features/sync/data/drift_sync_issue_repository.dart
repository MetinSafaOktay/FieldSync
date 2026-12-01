import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';

import '../../../core/database/app_database.dart';
import '../../../core/sync/conflict_resolver.dart';
import '../../../core/sync/outbox_writer.dart';
import '../../../core/sync/remote_change_source.dart';
import '../../../core/sync/sync_tables.dart';
import '../../work_orders/domain/entities/work_order_enums.dart';
import '../domain/entities/sync_issue.dart';
import '../domain/repositories/sync_issue_repository.dart';

@LazySingleton(as: SyncIssueRepository)
class DriftSyncIssueRepository implements SyncIssueRepository {
  DriftSyncIssueRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<List<SyncIssue>> watchIssues() {
    final query = _db.select(_db.outbox)
      ..where((o) => o.status.equals(OutboxStatus.pending).not())
      ..orderBy([(o) => OrderingTerm.asc(o.createdAt)]);
    return query.watch().asyncMap(
      (entries) => Future.wait(entries.map(_toIssue)),
    );
  }

  Future<SyncIssue> _toIssue(OutboxEntry e) async {
    final mine = jsonDecode(e.fields) as Map<String, Object?>;
    final server = e.serverRow == null
        ? const <String, Object?>{}
        : jsonDecode(e.serverRow!) as Map<String, Object?>;
    final kind = e.status == OutboxStatus.conflict
        ? SyncIssueKind.conflict
        : SyncIssueKind.rejected;

    // Timestamps follow their column; showing them separately adds noise.
    final columns = mine.keys.where(
      (k) =>
          !ConflictResolver.derivedFrom.containsKey(k) ||
          !mine.containsKey(ConflictResolver.derivedFrom[k]),
    );

    return SyncIssue(
      id: e.id,
      kind: kind,
      table: e.entityTable,
      rowId: e.rowId,
      workOrderId: e.workOrderId,
      workOrderNumber: await _workOrderNumber(e.workOrderId),
      subject: await _subject(e),
      error: e.lastError,
      diffs: [
        for (final c in columns)
          FieldDiff(column: c, mine: mine[c], server: server[c]),
      ],
      canKeepMine: kind == SyncIssueKind.conflict && _canKeepMine(mine, server),
    );
  }

  bool _canKeepMine(Map<String, Object?> mine, Map<String, Object?> server) {
    if (server.isEmpty) return false;
    final to = mine['status'];
    final from = server['status'];
    if (to is String && from is String) {
      return WorkOrderStatus.canTechnicianMove(
        WorkOrderStatus.fromWire(from),
        WorkOrderStatus.fromWire(to),
      );
    }
    return true;
  }

  Future<String?> _workOrderNumber(String? id) async {
    if (id == null) return null;
    final row = await (_db.select(
      _db.workOrders,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row?.number;
  }

  Future<String?> _subject(OutboxEntry e) async {
    switch (e.entityTable) {
      case 'checklist_items':
        final item = await (_db.select(
          _db.checklistItems,
        )..where((t) => t.id.equals(e.rowId))).getSingleOrNull();
        return item?.label;
      case 'work_order_notes':
        final mine = jsonDecode(e.fields) as Map<String, Object?>;
        return mine['body'] as String?;
      default:
        return null;
    }
  }

  Future<OutboxEntry> _entry(String id) =>
      (_db.select(_db.outbox)..where((o) => o.id.equals(id))).getSingle();

  @override
  Future<void> keepMine(String issueId) => _db.transaction(() async {
    final e = await _entry(issueId);
    if (e.serverRow == null) {
      throw StateError('Only conflicts with a server row can be kept');
    }
    final server = jsonDecode(e.serverRow!) as Map<String, Object?>;
    final mine = jsonDecode(e.fields) as Map<String, Object?>;

    // Same as an automatic rebase, decided by the technician.
    await syncTablesByName[e.entityTable]!.upsert(
      _db,
      <String, Object?>{...server, ...mine} as JsonRow,
    );
    await (_db.update(_db.outbox)..where((o) => o.id.equals(e.id))).write(
      OutboxCompanion(
        status: const Value(OutboxStatus.pending),
        baseVersion: Value(server['version'] as int?),
        baseFields: Value(
          jsonEncode({for (final k in mine.keys) k: server[k]}),
        ),
        serverRow: const Value(null),
        lastError: const Value(null),
      ),
    );
  });

  @override
  Future<void> acceptServer(String issueId) => _db.transaction(() async {
    final e = await _entry(issueId);
    // A row that only ever existed on this device goes with its change.
    if (e.op == OutboxOp.insert && e.status == OutboxStatus.rejected) {
      await syncTablesByName[e.entityTable]!.deleteRow(_db, e.rowId);
    }
    await (_db.delete(_db.outbox)..where((o) => o.id.equals(issueId))).go();
  });
}
