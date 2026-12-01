import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';

abstract final class OutboxOp {
  static const insert = 'insert';
  static const update = 'update';
  static const delete = 'delete';
}

abstract final class OutboxStatus {
  static const pending = 'pending';
  static const conflict = 'conflict';
  static const rejected = 'rejected';
}

/// Records local changes in the outbox. Call it inside the same transaction
/// that writes the local row, so the UI and the outbox never disagree.
@lazySingleton
class OutboxWriter {
  OutboxWriter(this._db, [@ignoreParam Uuid? uuid])
    : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  Future<void> record({
    required String table,
    required String rowId,
    required String op,
    required Map<String, Object?> fields,
    int? baseVersion,
    Map<String, Object?>? baseFields,
    String? workOrderId,
  }) async {
    // An entry that was never sent can absorb later edits. One that was sent
    // may already be applied on the server (with a lost response): changing
    // its fields under the same change id would make a replay drop them.
    final open =
        await (_db.select(_db.outbox)
              ..where(
                (o) =>
                    o.entityTable.equals(table) &
                    o.rowId.equals(rowId) &
                    o.status.equals(OutboxStatus.pending) &
                    o.attempts.equals(0),
              )
              ..orderBy([(o) => OrderingTerm.desc(o.createdAt)])
              ..limit(1))
            .getSingleOrNull();

    if (open != null) {
      if (open.op == OutboxOp.insert && op == OutboxOp.delete) {
        // Created and deleted before the server ever saw it.
        await (_db.delete(_db.outbox)..where((o) => o.id.equals(open.id))).go();
        return;
      }
      final merged = {
        ...(jsonDecode(open.fields) as Map<String, Object?>),
        ...fields,
      };
      // Keep the value each column had before the FIRST edit.
      final base = {
        ...?baseFields,
        if (open.baseFields != null)
          ...(jsonDecode(open.baseFields!) as Map<String, Object?>),
      };
      await (_db.update(_db.outbox)..where((o) => o.id.equals(open.id))).write(
        OutboxCompanion(
          op: Value(open.op == OutboxOp.insert ? OutboxOp.insert : op),
          fields: Value(jsonEncode(merged)),
          baseFields: Value(base.isEmpty ? null : jsonEncode(base)),
        ),
      );
      return;
    }

    await _db
        .into(_db.outbox)
        .insert(
          OutboxCompanion.insert(
            id: _uuid.v4(),
            entityTable: table,
            rowId: rowId,
            workOrderId: Value(workOrderId),
            op: op,
            fields: jsonEncode(fields),
            baseVersion: Value(baseVersion),
            baseFields: Value(
              baseFields == null ? null : jsonEncode(baseFields),
            ),
            createdAt: DateTime.now().toUtc(),
          ),
        );
  }
}
