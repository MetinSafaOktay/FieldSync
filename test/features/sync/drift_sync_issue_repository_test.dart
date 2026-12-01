import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:fieldsync/core/database/app_database.dart';
import 'package:fieldsync/core/sync/outbox_writer.dart';
import 'package:fieldsync/core/sync/pull_service.dart';
import 'package:fieldsync/core/sync/push_service.dart';
import 'package:fieldsync/features/sync/data/drift_sync_issue_repository.dart';
import 'package:fieldsync/features/sync/domain/entities/sync_issue.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_remote_change_source.dart';

void main() {
  late AppDatabase db;
  late FakeRemoteChangeSource server;
  late PushService push;
  late DriftSyncIssueRepository issues;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    server = FakeRemoteChangeSource();
    push = PushService(db, server);
    issues = DriftSyncIssueRepository(db);
    server
      ..put('customers', customerJson('c1'))
      ..put('work_orders', workOrderJson('w1', customerId: 'c1', version: 3));
    await PullService(db, server).pull();
  });

  tearDown(() => db.close());

  Future<WorkOrderRow> local() =>
      (db.select(db.workOrders)..where((t) => t.id.equals('w1'))).getSingle();

  /// Technician changes the status offline, then the office changes it too.
  Future<void> conflictOnStatus({
    required String mine,
    required String office,
  }) async {
    final row = await local();
    await db.transaction(() async {
      await (db.update(db.workOrders)..where((t) => t.id.equals('w1'))).write(
        WorkOrdersCompanion(status: Value(mine)),
      );
      await OutboxWriter(db).record(
        table: 'work_orders',
        rowId: 'w1',
        op: OutboxOp.update,
        fields: {'status': mine},
        baseVersion: row.version,
        baseFields: {'status': row.status},
        workOrderId: 'w1',
      );
    });
    server.put(
      'work_orders',
      workOrderJson('w1', customerId: 'c1', version: 4, status: office),
    );
    await push.push();
  }

  test('a conflict shows both values next to each other', () async {
    await conflictOnStatus(mine: 'en_route', office: 'cancelled');

    final issue = (await issues.watchIssues().first).single;
    expect(issue.kind, SyncIssueKind.conflict);
    expect(issue.workOrderNumber, 'WO-w1');
    expect(issue.diffs, const [
      FieldDiff(column: 'status', mine: 'en_route', server: 'cancelled'),
    ]);
    // A cancelled job cannot be reopened by the technician.
    expect(issue.canKeepMine, isFalse);
  });

  test('accepting the server version clears the issue', () async {
    await conflictOnStatus(mine: 'en_route', office: 'cancelled');
    final issue = (await issues.watchIssues().first).single;

    await issues.acceptServer(issue.id);

    expect(await issues.watchIssues().first, isEmpty);
    expect((await local()).status, 'cancelled');
  });

  test('keeping mine re-queues it on top of the server version', () async {
    // The office moved the job along; the technician went further.
    await conflictOnStatus(mine: 'in_progress', office: 'en_route');
    final issue = (await issues.watchIssues().first).single;
    expect(issue.canKeepMine, isTrue);

    await issues.keepMine(issue.id);
    expect((await local()).status, 'in_progress');
    expect(await issues.watchIssues().first, isEmpty);

    final result = await push.push();

    expect(result.applied, 1);
    expect(server.row('work_orders', 'w1')!['status'], 'in_progress');
    expect(await db.select(db.outbox).get(), isEmpty);
  });

  test('rejected changes are listed with the reason', () async {
    server.forbiddenColumns = {'status'};
    final row = await local();
    await OutboxWriter(db).record(
      table: 'work_orders',
      rowId: 'w1',
      op: OutboxOp.update,
      fields: {'status': 'en_route'},
      baseVersion: row.version,
      workOrderId: 'w1',
    );
    await push.push();

    final issue = (await issues.watchIssues().first).single;
    expect(issue.kind, SyncIssueKind.rejected);
    expect(issue.error, contains('not writable'));
    expect(issue.canKeepMine, isFalse);
  });
}
