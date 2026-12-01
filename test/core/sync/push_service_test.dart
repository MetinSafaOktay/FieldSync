import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:fieldsync/core/database/app_database.dart';
import 'package:fieldsync/core/error/failures.dart';
import 'package:fieldsync/core/sync/outbox_writer.dart';
import 'package:fieldsync/core/sync/pull_service.dart';
import 'package:fieldsync/core/sync/push_service.dart';
import 'package:fieldsync/core/sync/sync_engine.dart';
import 'package:fieldsync/core/sync/sync_tables.dart';
import 'package:fieldsync/core/sync/upload_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_file_stores.dart';
import '../../helpers/fake_remote_change_source.dart';

void main() {
  late AppDatabase db;
  late FakeRemoteChangeSource server;
  late OutboxWriter writer;
  late PushService push;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    server = FakeRemoteChangeSource();
    writer = OutboxWriter(db);
    push = PushService(db, server);

    // Same starting point on both sides.
    server
      ..put('customers', customerJson('c1'))
      ..put('work_orders', workOrderJson('w1', customerId: 'c1', version: 3))
      ..put('checklist_items', checklistJson('i1', workOrderId: 'w1'));
    await PullService(db, server).pull();
  });

  tearDown(() => db.close());

  Future<WorkOrderRow> localWorkOrder() =>
      (db.select(db.workOrders)..where((t) => t.id.equals('w1'))).getSingle();
  Future<List<OutboxEntry>> outbox() => db.select(db.outbox).get();

  /// What the repository does: write locally, record in the outbox.
  Future<void> localStatus(String status, {bool trackBase = false}) async {
    final row = await localWorkOrder();
    await db.transaction(() async {
      await (db.update(db.workOrders)..where((t) => t.id.equals('w1'))).write(
        WorkOrdersCompanion(status: Value(status)),
      );
      await writer.record(
        table: 'work_orders',
        rowId: 'w1',
        op: OutboxOp.update,
        fields: {'status': status},
        baseVersion: row.version,
        baseFields: trackBase ? {'status': row.status} : null,
        workOrderId: 'w1',
      );
    });
  }

  test(
    'applied changes take the server version and leave the outbox',
    () async {
      await localStatus('en_route');

      final result = await push.push();

      expect(result.applied, 1);
      expect(await outbox(), isEmpty);
      final row = await localWorkOrder();
      expect(row.status, 'en_route');
      expect(row.version, 4);
      expect(server.row('work_orders', 'w1')!['status'], 'en_route');
    },
  );

  test('a second edit of a sent row is rebased onto the new version', () async {
    await localStatus('en_route');
    // Simulate a send whose response never arrived, then another edit.
    await db.update(db.outbox).write(const OutboxCompanion(attempts: Value(1)));
    await localStatus('in_progress');
    expect(await outbox(), hasLength(2));

    final result = await push.push();

    expect(result.applied, 2);
    // Never two changes for the same row in one request.
    expect(server.pushed.every((batch) => batch.length == 1), isTrue);
    expect(server.row('work_orders', 'w1')!['status'], 'in_progress');
    expect((await localWorkOrder()).version, 5);
  });

  test('conflicts keep the change and show the server state', () async {
    await localStatus('en_route');
    // The office changed the work order meanwhile.
    server.put(
      'work_orders',
      workOrderJson('w1', customerId: 'c1', version: 4, status: 'cancelled'),
    );

    final result = await push.push();

    expect(result.conflicts, 1);
    final entry = (await outbox()).single;
    expect(entry.status, OutboxStatus.conflict);
    expect(entry.serverRow, contains('cancelled'));
    final row = await localWorkOrder();
    expect(row.status, 'cancelled');
    expect(row.version, 4);
  });

  test('rejected changes are kept and the local row is restored', () async {
    server.forbiddenColumns = {'status'};
    await localStatus('en_route');

    final result = await push.push();

    expect(result.rejected, 1);
    final entry = (await outbox()).single;
    expect(entry.status, OutboxStatus.rejected);
    expect(entry.lastError, contains('not writable'));
    expect((await localWorkOrder()).status, 'assigned');
  });

  test('a rejected insert removes the local-only row', () async {
    await db.transaction(() async {
      await db
          .into(db.workOrderNotes)
          .insert(
            WorkOrderNotesCompanion.insert(
              id: 'n1',
              version: 0,
              updatedAt: DateTime.utc(2026),
              workOrderId: 'w1',
              authorId: 'tech-1',
              body: 'secret',
              createdAt: DateTime.utc(2026),
            ),
          );
      await writer.record(
        table: 'work_order_notes',
        rowId: 'n1',
        op: OutboxOp.insert,
        fields: {'work_order_id': 'w1', 'body': 'secret'},
      );
    });
    server.forbiddenColumns = {'body'};

    await push.push();

    expect(await db.select(db.workOrderNotes).get(), isEmpty);
  });

  test('offline: entries stay pending and count the attempt', () async {
    await localStatus('en_route');
    server.offline = true;

    await expectLater(push.push(), throwsA(isA<NetworkFailure>()));

    final entry = (await outbox()).single;
    expect(entry.status, OutboxStatus.pending);
    expect(entry.attempts, 1);
    expect((await localWorkOrder()).status, 'en_route');
  });

  test('pull does not overwrite rows with unsent changes', () async {
    await localStatus('en_route');
    server.put(
      'work_orders',
      workOrderJson(
        'w1',
        customerId: 'c1',
        version: 4,
        updatedAt: ts(40),
        title: 'Renamed in the office',
      ),
    );

    await PullService(db, server).pull();

    expect((await localWorkOrder()).status, 'en_route');
  });

  test('sync pushes first, so the pull sees our own change', () async {
    final engine = SyncEngine(
      db,
      UploadService(db, MemoryFileStore(), FakeRemoteFileStore()),
      push,
      PullService(db, server),
    );
    await localStatus('en_route');

    final result = await engine.sync();

    expect(result.push.applied, 1);
    expect(await outbox(), isEmpty);
    expect((await localWorkOrder()).status, 'en_route');
  });

  test('outbox summary separates pending from needs-attention', () async {
    final engine = SyncEngine(
      db,
      UploadService(db, MemoryFileStore(), FakeRemoteFileStore()),
      push,
      PullService(db, server),
    );
    await localStatus('en_route');
    await checklistItemsSync.upsert(db, checklistJson('i1', workOrderId: 'w1'));
    await db
        .into(db.outbox)
        .insert(
          OutboxCompanion.insert(
            id: 'x',
            entityTable: 'checklist_items',
            rowId: 'i1',
            op: OutboxOp.update,
            fields: '{}',
            createdAt: DateTime.utc(2026),
            status: const Value(OutboxStatus.rejected),
          ),
        );

    final summary = await engine.watchOutbox().first;

    expect(summary.pending, 1);
    expect(summary.needsAttention, 1);
  });

  group('field-level merge', () {
    test('office edits to other columns merge without asking', () async {
      await localStatus('en_route', trackBase: true);
      // The office renamed the job meanwhile (version 3 -> 4).
      server.put(
        'work_orders',
        workOrderJson('w1', customerId: 'c1', version: 4, title: 'Renamed'),
      );

      final result = await push.push();

      expect(result.autoMerged, 1);
      expect(result.applied, 1);
      expect(result.conflicts, 0);
      final onServer = server.row('work_orders', 'w1')!;
      expect(onServer['status'], 'en_route');
      expect(onServer['title'], 'Renamed');
      expect(await outbox(), isEmpty);
      final local = await localWorkOrder();
      expect(local.title, 'Renamed');
      expect(local.status, 'en_route');
      expect(local.version, 5);
    });

    test('a change the server already has is dropped', () async {
      await localStatus('en_route', trackBase: true);
      server.put(
        'work_orders',
        workOrderJson('w1', customerId: 'c1', version: 4, status: 'en_route'),
      );

      final result = await push.push();

      expect(result.autoMerged, 1);
      expect(result.applied, 0);
      expect(await outbox(), isEmpty);
      expect(server.pushed, hasLength(1));
    });

    test(
      'opposite changes wait for the technician and block the row',
      () async {
        await localStatus('en_route', trackBase: true);
        server.put(
          'work_orders',
          workOrderJson(
            'w1',
            customerId: 'c1',
            version: 4,
            status: 'cancelled',
          ),
        );

        final result = await push.push();
        expect(result.conflicts, 1);

        // A later edit of the same row must not overtake the conflict.
        await localStatus('in_progress', trackBase: true);
        final again = await push.push();

        expect(again.applied, 0);
        expect(server.pushed, hasLength(1));
        final statuses = (await outbox()).map((e) => e.status).toSet();
        expect(statuses, {OutboxStatus.conflict, OutboxStatus.pending});
      },
    );
  });
}
