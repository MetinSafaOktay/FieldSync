import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../database/tables.dart';
import 'remote_change_source.dart';

DateTime _ts(Object? v) => DateTime.parse(v! as String).toUtc();
DateTime? _tsOrNull(Object? v) => v == null ? null : _ts(v);
double? _double(Object? v) => (v as num?)?.toDouble();

/// How one server table maps onto its local Drift table.
final class SyncTable {
  const SyncTable({
    required this.remoteName,
    required this.toCompanion,
    required this.table,
    this.workOrderColumn,
  });

  final String remoteName;
  final Insertable<Object> Function(JsonRow row) toCompanion;
  final TableInfo<Table, Object> Function(AppDatabase db) table;

  /// Foreign key to `work_orders`, for child tables.
  final String? workOrderColumn;

  /// Removes a local row, e.g. after the server rejected its creation.
  Future<void> deleteRow(AppDatabase db, String id) {
    final t = table(db);
    return (db.delete(
      t,
    )..where((row) => (row as SyncColumns).id.equals(id))).go();
  }

  /// Inserts the row, or updates it unless the local copy is newer.
  Future<void> upsert(AppDatabase db, JsonRow row) {
    final t = table(db);
    final companion = toCompanion(row);
    final incoming = row['version'] as int;
    return db
        .into(t)
        .insert(
          companion,
          onConflict: DoUpdate(
            (_) => companion,
            where: (old) =>
                (old as SyncColumns).version.isSmallerOrEqualValue(incoming),
          ),
        );
  }
}

final customersSync = SyncTable(
  remoteName: 'customers',
  table: (db) => db.customers,
  toCompanion: (r) => CustomersCompanion.insert(
    id: r['id'] as String,
    version: r['version'] as int,
    updatedAt: _ts(r['updated_at']),
    deletedAt: Value(_tsOrNull(r['deleted_at'])),
    name: r['name'] as String,
    phone: Value(r['phone'] as String?),
    email: Value(r['email'] as String?),
    address: r['address'] as String,
    latitude: Value(_double(r['latitude'])),
    longitude: Value(_double(r['longitude'])),
  ),
);

final workOrdersSync = SyncTable(
  remoteName: 'work_orders',
  table: (db) => db.workOrders,
  toCompanion: (r) => WorkOrdersCompanion.insert(
    id: r['id'] as String,
    version: r['version'] as int,
    updatedAt: _ts(r['updated_at']),
    deletedAt: Value(_tsOrNull(r['deleted_at'])),
    number: r['number'] as String,
    customerId: r['customer_id'] as String,
    assignedTo: Value(r['assigned_to'] as String?),
    title: r['title'] as String,
    description: r['description'] as String,
    priority: r['priority'] as String,
    status: r['status'] as String,
    scheduledStart: Value(_tsOrNull(r['scheduled_start'])),
    scheduledEnd: Value(_tsOrNull(r['scheduled_end'])),
    startedAt: Value(_tsOrNull(r['started_at'])),
    completedAt: Value(_tsOrNull(r['completed_at'])),
    createdAt: _ts(r['created_at']),
  ),
);

final checklistItemsSync = SyncTable(
  remoteName: 'checklist_items',
  table: (db) => db.checklistItems,
  workOrderColumn: 'work_order_id',
  toCompanion: (r) => ChecklistItemsCompanion.insert(
    id: r['id'] as String,
    version: r['version'] as int,
    updatedAt: _ts(r['updated_at']),
    deletedAt: Value(_tsOrNull(r['deleted_at'])),
    workOrderId: r['work_order_id'] as String,
    label: r['label'] as String,
    position: r['position'] as int,
    isDone: r['is_done'] as bool,
    doneAt: Value(_tsOrNull(r['done_at'])),
  ),
);

final workOrderNotesSync = SyncTable(
  remoteName: 'work_order_notes',
  table: (db) => db.workOrderNotes,
  workOrderColumn: 'work_order_id',
  toCompanion: (r) => WorkOrderNotesCompanion.insert(
    id: r['id'] as String,
    version: r['version'] as int,
    updatedAt: _ts(r['updated_at']),
    deletedAt: Value(_tsOrNull(r['deleted_at'])),
    workOrderId: r['work_order_id'] as String,
    authorId: r['author_id'] as String,
    body: r['body'] as String,
    createdAt: _ts(r['created_at']),
  ),
);

final attachmentsSync = SyncTable(
  remoteName: 'attachments',
  table: (db) => db.attachments,
  workOrderColumn: 'work_order_id',
  toCompanion: (r) => AttachmentsCompanion.insert(
    id: r['id'] as String,
    version: r['version'] as int,
    updatedAt: _ts(r['updated_at']),
    deletedAt: Value(_tsOrNull(r['deleted_at'])),
    workOrderId: r['work_order_id'] as String,
    kind: r['kind'] as String,
    storagePath: r['storage_path'] as String,
    mimeType: r['mime_type'] as String,
    sizeBytes: r['size_bytes'] as int,
    capturedAt: _ts(r['captured_at']),
    createdBy: r['created_by'] as String,
  ),
);

/// Child tables of a work order, pulled after `work_orders`.
final childSyncTables = [
  checklistItemsSync,
  workOrderNotesSync,
  attachmentsSync,
];

/// Every synced table by its server name.
final syncTablesByName = {
  for (final t in [
    customersSync,
    workOrdersSync,
    checklistItemsSync,
    workOrderNotesSync,
    attachmentsSync,
  ])
    t.remoteName: t,
};
