import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'app_database.steps.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Customers,
    WorkOrders,
    ChecklistItems,
    WorkOrderNotes,
    Attachments,
    SyncCursors,
    Outbox,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(
        executor ??
            driftDatabase(
              name: 'fieldsync',
              // The background sync isolate and the UI share one database.
              native: const DriftNativeOptions(shareAcrossIsolates: true),
            ),
      );

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await m.createIndex(
        Index(
          'work_orders_scheduled_start_idx',
          'CREATE INDEX work_orders_scheduled_start_idx '
              'ON work_orders (scheduled_start)',
        ),
      );
      await m.createIndex(
        Index(
          'checklist_items_work_order_id_idx',
          'CREATE INDEX checklist_items_work_order_id_idx '
              'ON checklist_items (work_order_id)',
        ),
      );
      await _createOutboxIndex(m);
    },
    onUpgrade: stepByStep(
      from1To2: (m, schema) async {
        await m.createTable(schema.outbox);
        await _createOutboxIndex(m);
      },
      from2To3: (m, schema) async {
        await m.addColumn(schema.outbox, schema.outbox.baseFields);
      },
      from3To4: (m, schema) async {
        await m.addColumn(schema.attachments, schema.attachments.localPath);
        await m.addColumn(schema.attachments, schema.attachments.uploaded);
      },
    ),
  );

  Future<void> _createOutboxIndex(Migrator m) => m.createIndex(
    Index(
      'outbox_row_idx',
      'CREATE INDEX outbox_row_idx ON outbox (entity_table, row_id)',
    ),
  );

  /// Removes every local row, e.g. when the user signs out.
  Future<void> clearAll() => transaction(() async {
    for (final table in allTables) {
      await delete(table).go();
    }
  });
}
