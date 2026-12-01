import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';

import '../database/app_database.dart';
import 'outbox_writer.dart';
import 'remote_change_source.dart';
import 'sync_tables.dart';

final class PullResult {
  const PullResult({required this.rowsApplied, required this.rowsPruned});

  final int rowsApplied;
  final int rowsPruned;
}

/// Brings the local database up to date with what the server lets this user
/// see. Safe to run repeatedly; concurrent calls share one run.
///
/// Per table, rows with `updated_at >= cursor - overlap` are fetched page by
/// page and applied only when they are not older than the local copy. The
/// overlap covers transactions that committed out of `updated_at` order.
///
/// Two cases an `updated_at` cursor alone cannot see are handled explicitly:
/// * a work order newly assigned to the user may reference a customer and
///   child rows that have not changed for a long time: they are backfilled;
/// * a work order taken away from the user disappears behind row level
///   security without producing a change: it is pruned locally.
@lazySingleton
class PullService {
  PullService(this._db, this._remote);

  static const pageSize = 500;
  static const overlap = Duration(seconds: 5);

  final AppDatabase _db;
  final RemoteChangeSource _remote;

  Future<PullResult>? _running;

  Future<PullResult> pull() => _running ??= _pull().whenComplete(() {
    _running = null;
  });

  Future<PullResult> _pull() async {
    var applied = 0;

    final knownWorkOrders = await _localIds(_db.workOrders, _db.workOrders.id);
    final pulledWorkOrders = <String>{};
    applied += await _pullTable(
      workOrdersSync,
      onRow: (r) => pulledWorkOrders.add(r['id'] as String),
    );
    final newWorkOrders = pulledWorkOrders.difference(knownWorkOrders);

    applied += await _pullTable(customersSync);
    applied += await _backfillCustomers();

    for (final table in childSyncTables) {
      // Without a cursor the table is pulled in full anyway.
      final incremental = await _readCursor(table.remoteName) != null;
      applied += await _pullTable(table);
      if (incremental && newWorkOrders.isNotEmpty) {
        final rows = await _remote.fetchWhereIn(
          table.remoteName,
          table.workOrderColumn!,
          newWorkOrders,
        );
        await _apply(table, rows);
        applied += rows.length;
      }
    }

    final pruned = await _pruneInaccessible();
    return PullResult(rowsApplied: applied, rowsPruned: pruned);
  }

  Future<int> _pullTable(
    SyncTable table, {
    void Function(JsonRow row)? onRow,
  }) async {
    final cursor = await _readCursor(table.remoteName);
    final since = cursor?.subtract(overlap);
    var newest = cursor;
    var offset = 0;
    var count = 0;

    while (true) {
      final rows = await _remote.fetchChanges(
        table.remoteName,
        since: since,
        offset: offset,
        limit: pageSize,
      );
      await _apply(table, rows);
      for (final row in rows) {
        onRow?.call(row);
        final updatedAt = DateTime.parse(row['updated_at'] as String).toUtc();
        if (newest == null || updatedAt.isAfter(newest)) newest = updatedAt;
      }
      count += rows.length;
      if (rows.length < pageSize) break;
      offset += pageSize;
    }

    if (newest != null && newest != cursor) {
      await _db
          .into(_db.syncCursors)
          .insertOnConflictUpdate(
            SyncCursorsCompanion.insert(
              remoteTable: table.remoteName,
              lastUpdatedAt: newest,
            ),
          );
    }
    return count;
  }

  Future<void> _apply(SyncTable table, List<JsonRow> rows) async {
    if (rows.isEmpty) return;
    // Rows with local edits waiting to be pushed keep the local values;
    // the push answer (or a later pull) brings them up to date.
    final pending =
        await (_db.selectOnly(_db.outbox)
              ..addColumns([_db.outbox.rowId])
              ..where(
                _db.outbox.entityTable.equals(table.remoteName) &
                    _db.outbox.status.equals(OutboxStatus.pending),
              ))
            .map((r) => r.read(_db.outbox.rowId)!)
            .get();
    final skip = pending.toSet();
    await _db.transaction(() async {
      for (final row in rows) {
        if (skip.contains(row['id'])) continue;
        await table.upsert(_db, row);
      }
    });
  }

  /// Fetches customers referenced by local work orders but missing locally.
  Future<int> _backfillCustomers() async {
    final referenced =
        await (_db.selectOnly(_db.workOrders, distinct: true)
              ..addColumns([_db.workOrders.customerId]))
            .map((r) => r.read(_db.workOrders.customerId)!)
            .get();
    final known = await _localIds(_db.customers, _db.customers.id);
    final missing = referenced.toSet().difference(known);
    if (missing.isEmpty) return 0;
    final rows = await _remote.fetchWhereIn('customers', 'id', missing);
    await _apply(customersSync, rows);
    return rows.length;
  }

  /// Removes work orders the server no longer shows to this user, their
  /// child rows, and customers nothing refers to anymore.
  Future<int> _pruneInaccessible() async {
    final visible = await _remote.fetchIds('work_orders');
    final local = await _localIds(_db.workOrders, _db.workOrders.id);
    final gone = local.difference(visible);

    return _db.transaction(() async {
      var removed = 0;
      if (gone.isNotEmpty) {
        removed += await (_db.delete(
          _db.checklistItems,
        )..where((t) => t.workOrderId.isIn(gone))).go();
        removed += await (_db.delete(
          _db.workOrderNotes,
        )..where((t) => t.workOrderId.isIn(gone))).go();
        removed += await (_db.delete(
          _db.attachments,
        )..where((t) => t.workOrderId.isIn(gone))).go();
        removed += await (_db.delete(
          _db.workOrders,
        )..where((t) => t.id.isIn(gone))).go();
      }
      final stillReferenced = _db.selectOnly(_db.workOrders)
        ..addColumns([_db.workOrders.customerId]);
      removed += await (_db.delete(
        _db.customers,
      )..where((c) => c.id.isNotInQuery(stillReferenced))).go();
      return removed;
    });
  }

  Future<DateTime?> _readCursor(String table) async {
    final row = await (_db.select(
      _db.syncCursors,
    )..where((c) => c.remoteTable.equals(table))).getSingleOrNull();
    return row?.lastUpdatedAt;
  }

  Future<Set<String>> _localIds(
    ResultSetImplementation<HasResultSet, dynamic> table,
    GeneratedColumn<String> id,
  ) async {
    final rows = await (_db.selectOnly(
      table,
    )..addColumns([id])).map((r) => r.read(id)!).get();
    return rows.toSet();
  }
}
