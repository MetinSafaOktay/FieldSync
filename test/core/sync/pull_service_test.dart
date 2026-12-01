import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:fieldsync/core/database/app_database.dart';
import 'package:fieldsync/core/sync/pull_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_remote_change_source.dart';

void main() {
  late AppDatabase db;
  late FakeRemoteChangeSource remote;
  late PullService service;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeRemoteChangeSource();
    service = PullService(db, remote);
  });

  tearDown(() => db.close());

  Future<WorkOrderRow?> localWorkOrder(String id) => (db.select(
    db.workOrders,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  test('first pull downloads everything and stores cursors', () async {
    remote
      ..put('customers', customerJson('c1'))
      ..put(
        'work_orders',
        workOrderJson('w1', customerId: 'c1', updatedAt: ts(3)),
      )
      ..put('checklist_items', checklistJson('i1', workOrderId: 'w1'));

    final result = await service.pull();

    expect(result.rowsApplied, 3);
    expect(await db.select(db.customers).get(), hasLength(1));
    expect(await db.select(db.checklistItems).get(), hasLength(1));

    final cursor = await (db.select(
      db.syncCursors,
    )..where((c) => c.remoteTable.equals('work_orders'))).getSingle();
    expect(cursor.lastUpdatedAt, DateTime.parse(ts(3)));
  });

  test('keeps microsecond precision of server timestamps', () async {
    remote
      ..put('customers', customerJson('c1'))
      ..put('work_orders', workOrderJson('w1', customerId: 'c1'));
    await service.pull();

    final row = await localWorkOrder('w1');
    expect(row!.updatedAt.microsecond, 123);
    expect(row.updatedAt.isUtc, isTrue);
  });

  test('applies newer versions and ignores older ones', () async {
    remote
      ..put('customers', customerJson('c1'))
      ..put(
        'work_orders',
        workOrderJson(
          'w1',
          customerId: 'c1',
          version: 3,
          status: 'in_progress',
        ),
      );
    await service.pull();

    // A stale copy (e.g. replayed by the overlap window) must not win.
    remote.put(
      'work_orders',
      workOrderJson('w1', customerId: 'c1', version: 2, updatedAt: ts(1)),
    );
    await service.pull();
    expect((await localWorkOrder('w1'))!.status, 'in_progress');

    remote.put(
      'work_orders',
      workOrderJson(
        'w1',
        customerId: 'c1',
        version: 4,
        updatedAt: ts(2),
        status: 'completed',
      ),
    );
    await service.pull();
    final row = await localWorkOrder('w1');
    expect(row!.status, 'completed');
    expect(row.version, 4);
  });

  test('re-reads an overlap window before the cursor', () async {
    remote
      ..put('customers', customerJson('c1'))
      ..put(
        'work_orders',
        workOrderJson('w1', customerId: 'c1', updatedAt: ts(10)),
      );
    await service.pull();

    // Committed late with an updated_at slightly before the cursor.
    remote.put(
      'work_orders',
      workOrderJson('w2', customerId: 'c1', updatedAt: ts(9, 58)),
    );
    await service.pull();

    expect(await localWorkOrder('w2'), isNotNull);
  });

  test('stores tombstones instead of dropping rows', () async {
    remote
      ..put('customers', customerJson('c1'))
      ..put('work_orders', workOrderJson('w1', customerId: 'c1'));
    await service.pull();

    remote.put(
      'work_orders',
      workOrderJson(
        'w1',
        customerId: 'c1',
        version: 2,
        updatedAt: ts(5),
        deletedAt: ts(5),
      ),
    );
    await service.pull();

    expect((await localWorkOrder('w1'))!.deletedAt, isNotNull);
  });

  test('pages through large result sets', () async {
    remote.put('customers', customerJson('c1'));
    for (var i = 0; i < PullService.pageSize + 20; i++) {
      remote.put(
        'work_orders',
        workOrderJson('w${i.toString().padLeft(4, '0')}', customerId: 'c1'),
      );
    }

    await service.pull();

    final count = await db.workOrders.count().getSingle();
    expect(count, PullService.pageSize + 20);
  });

  test(
    'backfills customer and children of a newly assigned work order',
    () async {
      // Every table already has a cursor at minute 10.
      remote
        ..put('customers', customerJson('c1', updatedAt: ts(10)))
        ..put(
          'work_orders',
          workOrderJson('w1', customerId: 'c1', updatedAt: ts(10)),
        )
        ..put(
          'checklist_items',
          checklistJson('i1', workOrderId: 'w1', updatedAt: ts(10)),
        );
      await service.pull();

      // Old, unchanged rows (well before the cursors) the user could not see before the assignment.
      remote
        ..put('customers', customerJson('c2', updatedAt: ts(1)))
        ..put(
          'checklist_items',
          checklistJson('i2', workOrderId: 'w2', updatedAt: ts(1)),
        )
        ..put(
          'work_orders',
          workOrderJson('w2', customerId: 'c2', updatedAt: ts(20)),
        );
      await service.pull();

      final customers = await db.select(db.customers).get();
      expect(customers.map((c) => c.id), containsAll(['c1', 'c2']));
      final items = await db.select(db.checklistItems).get();
      expect(items.map((i) => i.id), containsAll(['i1', 'i2']));
      expect(
        remote.calls,
        containsAll(['wherein:customers', 'wherein:checklist_items']),
      );
    },
  );

  test('prunes work orders that were reassigned to someone else', () async {
    remote
      ..put('customers', customerJson('c1'))
      ..put('customers', customerJson('c2'))
      ..put('work_orders', workOrderJson('w1', customerId: 'c1'))
      ..put('work_orders', workOrderJson('w2', customerId: 'c2'))
      ..put('checklist_items', checklistJson('i2', workOrderId: 'w2'));
    await service.pull();

    // Row level security now hides w2 and its customer.
    remote
      ..remove('work_orders', 'w2')
      ..remove('customers', 'c2')
      ..remove('checklist_items', 'i2');
    final result = await service.pull();

    expect(await localWorkOrder('w2'), isNull);
    expect(await db.select(db.checklistItems).get(), isEmpty);
    final customers = await db.select(db.customers).get();
    expect(customers.map((c) => c.id), ['c1']);
    expect(result.rowsPruned, 3);
  });

  test('concurrent calls share a single run', () async {
    remote
      ..put('customers', customerJson('c1'))
      ..put('work_orders', workOrderJson('w1', customerId: 'c1'));

    await Future.wait([service.pull(), service.pull()]);

    expect(remote.calls.where((c) => c == 'changes:work_orders'), hasLength(1));
  });
}
