import 'dart:typed_data';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:fieldsync/core/database/app_database.dart';
import 'package:fieldsync/core/error/failures.dart';
import 'package:fieldsync/core/sync/outbox_writer.dart';
import 'package:fieldsync/core/sync/pull_service.dart';
import 'package:fieldsync/core/sync/push_service.dart';
import 'package:fieldsync/core/sync/sync_engine.dart';
import 'package:fieldsync/core/sync/upload_service.dart';
import 'package:fieldsync/features/auth/domain/entities/app_user.dart';
import 'package:fieldsync/features/work_orders/data/drift_work_order_repository.dart';
import 'package:fieldsync/features/work_orders/domain/entities/work_order_enums.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_file_stores.dart';
import '../../helpers/fake_remote_change_source.dart';
import '../../helpers/test_dependencies.dart';

void main() {
  late AppDatabase db;
  late MemoryFileStore local;
  late FakeRemoteFileStore storage;
  late FakeRemoteChangeSource server;
  late DriftWorkOrderRepository repository;
  late UploadService uploads;
  late PushService push;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    local = MemoryFileStore();
    storage = FakeRemoteFileStore();
    server = FakeRemoteChangeSource();
    uploads = UploadService(db, local, storage);
    push = PushService(db, server);
    repository = DriftWorkOrderRepository(
      db,
      OutboxWriter(db),
      FakeAuthRepository(const AppUser(id: 'tech-1', email: 't@f.test')),
      FixedClock(DateTime.utc(2026, 12, 1, 9)),
      local,
    );
    server
      ..put('customers', customerJson('c1'))
      ..put(
        'work_orders',
        workOrderJson('w1', customerId: 'c1', status: 'in_progress'),
      );
    await PullService(db, server).pull();
  });

  tearDown(() => db.close());

  Future<AttachmentRow> attachment() => db.select(db.attachments).getSingle();

  Future<void> photo() => repository.addAttachment(
    'w1',
    AttachmentKind.photo,
    Uint8List.fromList([1, 2, 3]),
  );

  test('uploads the file to its storage path and marks it', () async {
    await photo();
    final row = await attachment();

    expect(await uploads.upload(), 1);

    expect(storage.objects[row.storagePath], [1, 2, 3]);
    expect((await attachment()).uploaded, isTrue);
    expect(await uploads.upload(), 0);
  });

  test('a retried upload of an existing file counts as done', () async {
    await photo();
    final row = await attachment();
    // The previous attempt reached storage but the app never heard back.
    storage.objects[row.storagePath] = Uint8List.fromList([1, 2, 3]);

    expect(await uploads.upload(), 1);
    expect((await attachment()).uploaded, isTrue);
  });

  test('offline: files stay queued for the next round', () async {
    await photo();
    storage.offline = true;

    await expectLater(uploads.upload(), throwsA(isA<NetworkFailure>()));

    expect((await attachment()).uploaded, isFalse);
    final entry = (await db.select(db.outbox).get()).single;
    expect(entry.status, OutboxStatus.pending);
  });

  test(
    'a lost file becomes a sync issue instead of retrying forever',
    () async {
      await photo();
      local.files.clear();

      await uploads.upload();

      final entry = (await db.select(db.outbox).get()).single;
      expect(entry.status, OutboxStatus.rejected);
      expect(entry.lastError, startsWith('upload failed'));
    },
  );

  test('the attachment row waits for its file before it is pushed', () async {
    await photo();

    await push.push();
    expect(server.pushed, isEmpty);

    await uploads.upload();
    final result = await push.push();

    expect(result.applied, 1);
    expect(server.tables['attachments'], hasLength(1));
  });

  test(
    'one sync round uploads, pushes the signature, then completes',
    () async {
      final engine = SyncEngine(db, uploads, push, PullService(db, server));
      await repository.addAttachment(
        'w1',
        AttachmentKind.signature,
        Uint8List.fromList([7]),
      );
      await repository.advanceStatus('w1');

      final result = await engine.sync();

      expect(result.uploads, 1);
      expect(result.push.applied, 2);
      expect(server.row('work_orders', 'w1')!['status'], 'completed');
      // The signature row reached the server before the status change.
      final order = [
        for (final batch in server.pushed)
          for (final c in batch) c['table'],
      ];
      expect(
        order.indexOf('attachments'),
        lessThan(order.indexOf('work_orders')),
      );
    },
  );
}
