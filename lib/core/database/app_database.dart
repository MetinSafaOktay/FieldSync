import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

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
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'fieldsync'));

  @override
  int get schemaVersion => 1;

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
    },
  );

  /// Removes every local row, e.g. when the user signs out.
  Future<void> clearAll() => transaction(() async {
    for (final table in allTables) {
      await delete(table).go();
    }
  });
}
