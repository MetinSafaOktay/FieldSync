import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';

import '../database/app_database.dart';
import 'outbox_writer.dart';
import 'remote_change_source.dart';
import 'sync_tables.dart';

final class PushResult {
  const PushResult({this.applied = 0, this.conflicts = 0, this.rejected = 0});

  final int applied;
  final int conflicts;
  final int rejected;

  PushResult operator +(PushResult o) => PushResult(
    applied: applied + o.applied,
    conflicts: conflicts + o.conflicts,
    rejected: rejected + o.rejected,
  );
}

/// Sends pending outbox entries to the server and applies the answers.
///
/// * At most one entry per row goes into a batch: a second edit of the same
///   row must wait for the first one's new server version.
/// * applied  -> the server row replaces the local one, the entry is removed
///   and later entries for the same row are rebased onto the new version.
/// * conflict -> the entry is kept with the server row for resolution and the
///   local row shows the server state again.
/// * rejected -> the entry is kept with the reason and the local row is
///   restored from the server (or removed if it never existed there).
///
/// Network errors propagate; entries stay pending and are retried later.
@lazySingleton
class PushService {
  PushService(this._db, this._remote);

  static const batchSize = 100;
  static const _maxRounds = 50;

  final AppDatabase _db;
  final RemoteChangeSource _remote;

  Future<PushResult> push() async {
    var total = const PushResult();
    for (var round = 0; round < _maxRounds; round++) {
      final batch = await _nextBatch();
      if (batch.isEmpty) break;
      total += await _send(batch);
    }
    return total;
  }

  Future<List<OutboxEntry>> _nextBatch() async {
    final pending =
        await (_db.select(_db.outbox)
              ..where((o) => o.status.equals(OutboxStatus.pending))
              ..orderBy([(o) => OrderingTerm.asc(o.createdAt)]))
            .get();
    final seen = <String>{};
    final batch = <OutboxEntry>[];
    for (final e in pending) {
      if (seen.add('${e.entityTable}/${e.rowId}')) batch.add(e);
      if (batch.length == batchSize) break;
    }
    return batch;
  }

  Future<PushResult> _send(List<OutboxEntry> batch) async {
    final ids = batch.map((e) => e.id).toList();
    await (_db.update(_db.outbox)..where((o) => o.id.isIn(ids))).write(
      OutboxCompanion.custom(attempts: _db.outbox.attempts + const Constant(1)),
    );

    final results = await _remote.push([
      for (final e in batch)
        {
          'change_id': e.id,
          'table': e.entityTable,
          'op': e.op,
          'row_id': e.rowId,
          'base_version': e.baseVersion,
          'fields': jsonDecode(e.fields),
        },
    ]);

    final byId = {for (final e in batch) e.id: e};
    var result = const PushResult();
    for (final r in results) {
      final entry = byId[r['change_id']];
      if (entry == null) continue;
      final table = syncTablesByName[entry.entityTable]!;
      switch (r['status']) {
        case 'applied':
          await _applied(entry, table, r['row'] as JsonRow);
          result += const PushResult(applied: 1);
        case 'conflict':
          await _conflict(entry, table, r['row'] as JsonRow?);
          result += const PushResult(conflicts: 1);
        default:
          await _rejected(entry, table, r['error'] as String?);
          result += const PushResult(rejected: 1);
      }
    }
    return result;
  }

  Future<void> _applied(OutboxEntry e, SyncTable table, JsonRow row) =>
      _db.transaction(() async {
        await table.upsert(_db, row);
        await (_db.delete(_db.outbox)..where((o) => o.id.equals(e.id))).go();
        await (_db.update(_db.outbox)..where(
              (o) =>
                  o.entityTable.equals(e.entityTable) &
                  o.rowId.equals(e.rowId) &
                  o.status.equals(OutboxStatus.pending),
            ))
            .write(OutboxCompanion(baseVersion: Value(row['version'] as int)));
      });

  Future<void> _conflict(OutboxEntry e, SyncTable table, JsonRow? row) =>
      _db.transaction(() async {
        await _markFailed(
          e,
          OutboxStatus.conflict,
          serverRow: row == null ? null : jsonEncode(row),
        );
        if (row != null) await table.upsert(_db, row);
      });

  Future<void> _rejected(OutboxEntry e, SyncTable table, String? error) async {
    // Restore the local row from the server outside the transaction: the
    // fetch may fail offline, the rejection must still be recorded.
    await _markFailed(e, OutboxStatus.rejected, error: error);
    final rows = await _remote.fetchWhereIn(e.entityTable, 'id', [e.rowId]);
    if (rows.isEmpty) {
      await table.deleteRow(_db, e.rowId);
    } else {
      await table.upsert(_db, rows.single);
    }
  }

  Future<void> _markFailed(
    OutboxEntry e,
    String status, {
    String? error,
    String? serverRow,
  }) => (_db.update(_db.outbox)..where((o) => o.id.equals(e.id))).write(
    OutboxCompanion(
      status: Value(status),
      lastError: Value(error),
      serverRow: Value(serverRow),
    ),
  );
}
