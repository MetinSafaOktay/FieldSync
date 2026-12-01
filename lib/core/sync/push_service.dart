import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';

import '../database/app_database.dart';
import 'conflict_resolver.dart';
import 'outbox_writer.dart';
import 'remote_change_source.dart';
import 'sync_tables.dart';

final class PushResult {
  const PushResult({
    this.applied = 0,
    this.conflicts = 0,
    this.rejected = 0,
    this.autoMerged = 0,
  });

  final int applied;

  /// Conflicts left for the technician to resolve.
  final int conflicts;
  final int rejected;

  /// Conflicts resolved by the field-level merge (resent or dropped).
  final int autoMerged;

  PushResult operator +(PushResult o) => PushResult(
    applied: applied + o.applied,
    conflicts: conflicts + o.conflicts,
    rejected: rejected + o.rejected,
    autoMerged: autoMerged + o.autoMerged,
  );
}

/// Sends pending outbox entries to the server and applies the answers.
///
/// * At most one entry per row goes into a batch: a second edit of the same
///   row must wait for the first one's new server version.
/// * applied  -> the server row replaces the local one, the entry is removed
///   and later entries for the same row are rebased onto the new version.
/// * conflict -> a field-level merge is tried first (see [ConflictResolver]):
///   the change is dropped if the server already has it, or rebased onto the
///   new version and resent. Otherwise the entry is kept with the server row
///   for the technician, the local row shows the server state, and further
///   changes to that row wait until the conflict is resolved.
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
    final blocked =
        await (_db.selectOnly(_db.outbox)
              ..addColumns([_db.outbox.entityTable, _db.outbox.rowId])
              ..where(_db.outbox.status.equals(OutboxStatus.conflict)))
            .map(
              (r) =>
                  '${r.read(_db.outbox.entityTable)}/${r.read(_db.outbox.rowId)}',
            )
            .get();
    // Attachment rows wait for their file; the server checks it exists.
    final notUploaded =
        await (_db.selectOnly(_db.attachments)
              ..addColumns([_db.attachments.id])
              ..where(_db.attachments.uploaded.equals(false)))
            .map((r) => 'attachments/${r.read(_db.attachments.id)}')
            .get();
    // A row with an unresolved conflict sends nothing until it is resolved.
    final seen = {...blocked, ...notUploaded};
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
          result += await _conflict(entry, table, r['row'] as JsonRow?);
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

  Future<PushResult> _conflict(
    OutboxEntry e,
    SyncTable table,
    JsonRow? row,
  ) async {
    final outcome = row == null || e.op != OutboxOp.update
        ? const MergeManual([])
        : ConflictResolver.merge(
            mine: jsonDecode(e.fields) as Map<String, Object?>,
            base: e.baseFields == null
                ? null
                : jsonDecode(e.baseFields!) as Map<String, Object?>,
            server: row,
          );

    switch (outcome) {
      case MergeDrop():
        // The server already holds our values: behave as if applied.
        await _applied(e, table, row!);
        return const PushResult(autoMerged: 1);

      case MergeRebase(:final fields, :final baseFields):
        await _db.transaction(() async {
          await table.upsert(_db, row!);
          // Show the merged state: server row plus our columns.
          await table.upsert(_db, {...row, ...fields});
          await (_db.update(_db.outbox)..where((o) => o.id.equals(e.id))).write(
            OutboxCompanion(
              fields: Value(jsonEncode(fields)),
              baseFields: Value(jsonEncode(baseFields)),
              baseVersion: Value(row['version'] as int),
            ),
          );
        });
        return const PushResult(autoMerged: 1);

      case MergeManual():
        await _db.transaction(() async {
          await _markFailed(
            e,
            OutboxStatus.conflict,
            serverRow: row == null ? null : jsonEncode(row),
          );
          if (row != null) await table.upsert(_db, row);
        });
        return const PushResult(conflicts: 1);
    }
  }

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
