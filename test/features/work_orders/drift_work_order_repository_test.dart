import 'package:drift/native.dart';
import 'package:fieldsync/core/database/app_database.dart';
import 'package:fieldsync/core/sync/sync_tables.dart';
import 'package:fieldsync/features/work_orders/data/drift_work_order_repository.dart';
import 'package:fieldsync/features/work_orders/domain/entities/work_order_enums.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_remote_change_source.dart';

void main() {
  late AppDatabase db;
  late DriftWorkOrderRepository repository;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repository = DriftWorkOrderRepository(db);

    await customersSync.upsert(db, customerJson('c1'));
    for (final row in [
      workOrderJson('late', customerId: 'c1', scheduledStart: ts(50)),
      workOrderJson('early', customerId: 'c1', scheduledStart: ts(10)),
      workOrderJson('unscheduled', customerId: 'c1'),
      workOrderJson(
        'deleted',
        customerId: 'c1',
        scheduledStart: ts(5),
        deletedAt: ts(6),
      ),
      workOrderJson(
        'done',
        customerId: 'c1',
        status: 'completed',
        scheduledStart: ts(20),
      ),
    ]) {
      await workOrdersSync.upsert(db, row);
    }
    for (final row in [
      checklistJson('i2', workOrderId: 'early', position: 1, isDone: true),
      checklistJson('i1', workOrderId: 'early'),
      checklistJson('i3', workOrderId: 'early', position: 2),
    ]) {
      await checklistItemsSync.upsert(db, row);
    }
  });

  tearDown(() => db.close());

  test('lists live work orders by schedule, unscheduled last', () async {
    final list = await repository.watchAll().first;
    expect(list.map((w) => w.id), ['early', 'done', 'late', 'unscheduled']);
  });

  test('joins customer and checklist progress', () async {
    final early = (await repository.watchAll().first).first;
    expect(early.customer.name, 'Customer c1');
    expect(early.checklistDone, 1);
    expect(early.checklistTotal, 3);
    expect(early.status, WorkOrderStatus.assigned);
  });

  test('detail returns the ordered checklist', () async {
    final detail = await repository.watchDetail('early').first;
    expect(detail!.checklist.map((i) => i.id), ['i1', 'i2', 'i3']);
  });

  test('detail of a deleted or unknown work order is null', () async {
    expect(await repository.watchDetail('deleted').first, isNull);
    expect(await repository.watchDetail('nope').first, isNull);
  });

  test('watchers see changes written by the sync engine', () async {
    final updates = repository.watchAll().map((l) => l.length);
    final expectation = expectLater(updates, emitsInOrder([4, 5]));
    await Future<void>.delayed(Duration.zero);
    await workOrdersSync.upsert(
      db,
      workOrderJson('new', customerId: 'c1', scheduledStart: ts(30)),
    );
    await expectation;
  });
}
