import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:fieldsync/core/database/app_database.dart';
import 'package:fieldsync/core/error/failures.dart';
import 'package:fieldsync/core/sync/outbox_writer.dart';
import 'package:fieldsync/core/sync/sync_tables.dart';
import 'package:fieldsync/features/auth/domain/entities/app_user.dart';
import 'package:fieldsync/features/work_orders/data/drift_work_order_repository.dart';
import 'package:fieldsync/features/work_orders/domain/entities/work_order_enums.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_file_stores.dart';
import '../../helpers/fake_remote_change_source.dart';
import '../../helpers/test_dependencies.dart';

void main() {
  late AppDatabase db;
  late DriftWorkOrderRepository repository;
  late MemoryFileStore files;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    files = MemoryFileStore();
    repository = DriftWorkOrderRepository(
      db,
      OutboxWriter(db),
      FakeAuthRepository(const AppUser(id: 'tech-1', email: 't@f.test')),
      FixedClock(DateTime.utc(2026, 12, 1, 9)),
      files,
    );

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

  group('offline writes', () {
    Future<List<OutboxEntry>> outbox() => db.select(db.outbox).get();
    Future<WorkOrderRow> row(String id) =>
        (db.select(db.workOrders)..where((t) => t.id.equals(id))).getSingle();

    test('status advances step by step and is queued for push', () async {
      await repository.advanceStatus('late');
      expect((await row('late')).status, 'en_route');

      await repository.advanceStatus('late');
      final started = await row('late');
      expect(started.status, 'in_progress');
      expect(started.startedAt, DateTime.utc(2026, 12, 1, 9));

      // Both edits were never sent, so they share one outbox entry.
      final entry = (await outbox()).single;
      expect(entry.entityTable, 'work_orders');
      expect(entry.baseVersion, 1);
      expect(entry.fields, contains('"status":"in_progress"'));
      expect(entry.fields, contains('started_at'));
    });

    test('completing requires a fully ticked checklist', () async {
      await repository.advanceStatus('early');
      await repository.advanceStatus('early');

      await expectLater(
        repository.advanceStatus('early'),
        throwsA(
          isA<ValidationFailure>().having(
            (f) => f.code,
            'code',
            ValidationCode.checklistIncomplete,
          ),
        ),
      );

      for (final id in ['i1', 'i3']) {
        await repository.setChecklistItemDone(id, done: true);
      }
      // Same rule as the server: no completion without a signature.
      await expectLater(
        repository.advanceStatus('early'),
        throwsA(
          isA<ValidationFailure>().having(
            (f) => f.code,
            'code',
            ValidationCode.signatureRequired,
          ),
        ),
      );

      await repository.addAttachment(
        'early',
        AttachmentKind.signature,
        Uint8List.fromList([1, 2, 3]),
      );
      await repository.advanceStatus('early');
      expect((await row('early')).status, 'completed');
    });

    test('closed work orders cannot change', () async {
      await expectLater(
        repository.advanceStatus('done'),
        throwsA(isA<ValidationFailure>()),
      );
      await checklistItemsSync.upsert(
        db,
        checklistJson('d1', workOrderId: 'done'),
      );
      await expectLater(
        repository.setChecklistItemDone('d1', done: true),
        throwsA(
          isA<ValidationFailure>().having(
            (f) => f.code,
            'code',
            ValidationCode.workOrderClosed,
          ),
        ),
      );
      expect(await outbox(), isEmpty);
    });

    test('ticking an item updates progress and marks it pending', () async {
      await repository.setChecklistItemDone('i1', done: true);

      final detail = await repository.watchDetail('early').first;
      expect(detail!.workOrder.checklistDone, 2);
      expect(detail.workOrder.hasPendingChanges, isTrue);
      expect(
        detail.checklist.firstWhere((i) => i.id == 'i1').isPending,
        isTrue,
      );
      expect(
        detail.checklist.firstWhere((i) => i.id == 'i2').isPending,
        isFalse,
      );

      final list = await repository.watchAll().first;
      expect(list.firstWhere((w) => w.id == 'early').hasPendingChanges, isTrue);
      expect(list.firstWhere((w) => w.id == 'late').hasPendingChanges, isFalse);
    });

    test('notes are stored locally as mine and queued as inserts', () async {
      await repository.addNote('early', '  Compressor replaced  ');

      final note = (await repository.watchDetail('early').first)!.notes.single;
      expect(note.body, 'Compressor replaced');
      expect(note.isMine, isTrue);
      expect(note.isPending, isTrue);
      expect((await outbox()).single.op, OutboxOp.insert);
    });

    test('empty notes are refused', () async {
      await expectLater(
        repository.addNote('early', '   '),
        throwsA(isA<ValidationFailure>()),
      );
      expect(await outbox(), isEmpty);
    });
  });

  group('attachments', () {
    test('a photo is stored on the device and queued, not uploaded', () async {
      await repository.addAttachment(
        'early',
        AttachmentKind.photo,
        Uint8List.fromList([9, 9, 9]),
      );

      final row = (await db.select(db.attachments).get()).single;
      expect(row.uploaded, isFalse);
      expect(row.mimeType, 'image/jpeg');
      expect(row.storagePath, startsWith('early/'));
      expect(row.storagePath, endsWith('.jpg'));
      // Relative path: the app container may move between app updates.
      expect(row.localPath, 'attachments/${row.storagePath}');
      expect(files.files[row.localPath], [9, 9, 9]);

      final entry = (await db.select(db.outbox).get()).single;
      expect(entry.op, OutboxOp.insert);
      expect(entry.fields, contains('"kind":"photo"'));

      final detail = await repository.watchDetail('early').first;
      expect(detail!.attachments.single.isPending, isTrue);
      expect(detail.hasSignature, isFalse);
    });

    test('closed work orders take no attachments', () async {
      await expectLater(
        repository.addAttachment(
          'done',
          AttachmentKind.photo,
          Uint8List.fromList([1]),
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(files.files, isEmpty);
    });
  });
}
