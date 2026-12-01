import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:fieldsync/core/database/app_database.dart';
import 'package:fieldsync/core/sync/outbox_writer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late OutboxWriter writer;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    writer = OutboxWriter(db);
  });

  tearDown(() => db.close());

  Future<List<OutboxEntry>> entries() => db.select(db.outbox).get();
  Map<String, Object?> fieldsOf(OutboxEntry e) =>
      jsonDecode(e.fields) as Map<String, Object?>;

  Future<void> update(Map<String, Object?> fields, {int base = 3}) =>
      writer.record(
        table: 'work_orders',
        rowId: 'w1',
        op: OutboxOp.update,
        fields: fields,
        baseVersion: base,
        workOrderId: 'w1',
      );

  test('records a change with its base version', () async {
    await update({'status': 'en_route'});

    final e = (await entries()).single;
    expect(e.op, OutboxOp.update);
    expect(e.baseVersion, 3);
    expect(e.status, OutboxStatus.pending);
    expect(fieldsOf(e), {'status': 'en_route'});
  });

  test('merges edits into an entry that was never sent', () async {
    await update({'status': 'en_route'});
    // The local row still has version 3 until the server answers.
    await update({'status': 'in_progress', 'started_at': 'now'});

    final e = (await entries()).single;
    expect(fieldsOf(e), {'status': 'in_progress', 'started_at': 'now'});
    expect(e.baseVersion, 3);
  });

  test('never changes an entry that may already be on the server', () async {
    await update({'status': 'en_route'});
    await db.update(db.outbox).write(const OutboxCompanion(attempts: Value(1)));

    await update({'status': 'in_progress'});

    final all = await entries();
    expect(all, hasLength(2));
    final first = all.firstWhere((e) => e.attempts == 1);
    expect(fieldsOf(first), {'status': 'en_route'});
  });

  test('an insert absorbs later updates and stays an insert', () async {
    await writer.record(
      table: 'work_order_notes',
      rowId: 'n1',
      op: OutboxOp.insert,
      fields: {'work_order_id': 'w1', 'body': 'draft'},
    );
    await writer.record(
      table: 'work_order_notes',
      rowId: 'n1',
      op: OutboxOp.update,
      fields: {'body': 'final'},
    );

    final e = (await entries()).single;
    expect(e.op, OutboxOp.insert);
    expect(fieldsOf(e), {'work_order_id': 'w1', 'body': 'final'});
  });

  test('deleting an unsent insert drops it entirely', () async {
    await writer.record(
      table: 'work_order_notes',
      rowId: 'n1',
      op: OutboxOp.insert,
      fields: {'body': 'oops'},
    );
    await writer.record(
      table: 'work_order_notes',
      rowId: 'n1',
      op: OutboxOp.delete,
      fields: {},
    );

    expect(await entries(), isEmpty);
  });
}
