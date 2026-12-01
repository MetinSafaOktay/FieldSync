import 'package:drift/drift.dart';

/// Columns shared by every table that is synchronised with Supabase.
/// See the conventions in `supabase/migrations/*_initial_schema.sql`.
mixin SyncColumns on Table {
  TextColumn get id => text()();
  IntColumn get version => integer()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('CustomerRow')
class Customers extends Table with SyncColumns {
  TextColumn get name => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get email => text().nullable()();
  TextColumn get address => text()();
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
}

@DataClassName('WorkOrderRow')
class WorkOrders extends Table with SyncColumns {
  TextColumn get number => text()();
  TextColumn get customerId => text()();
  TextColumn get assignedTo => text().nullable()();
  TextColumn get title => text()();
  TextColumn get description => text()();
  TextColumn get priority => text()();
  TextColumn get status => text()();
  DateTimeColumn get scheduledStart => dateTime().nullable()();
  DateTimeColumn get scheduledEnd => dateTime().nullable()();
  DateTimeColumn get startedAt => dateTime().nullable()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

@DataClassName('ChecklistItemRow')
class ChecklistItems extends Table with SyncColumns {
  TextColumn get workOrderId => text()();
  TextColumn get label => text()();
  IntColumn get position => integer()();
  BoolColumn get isDone => boolean()();
  DateTimeColumn get doneAt => dateTime().nullable()();
}

@DataClassName('WorkOrderNoteRow')
class WorkOrderNotes extends Table with SyncColumns {
  TextColumn get workOrderId => text()();
  TextColumn get authorId => text()();
  TextColumn get body => text()();
  DateTimeColumn get createdAt => dateTime()();
}

@DataClassName('AttachmentRow')
class Attachments extends Table with SyncColumns {
  TextColumn get workOrderId => text()();
  TextColumn get kind => text()();
  TextColumn get storagePath => text()();
  TextColumn get mimeType => text()();
  IntColumn get sizeBytes => integer()();
  DateTimeColumn get capturedAt => dateTime()();
  TextColumn get createdBy => text()();

  /// File on this device, relative to the app's file store (local only).
  /// Absolute paths are not stored: iOS may move the app container.
  TextColumn get localPath => text().nullable()();

  /// Whether the file is in storage. Rows pulled from the server are.
  BoolColumn get uploaded => boolean().withDefault(const Constant(true))();
}

/// Incremental pull position per server table.
@DataClassName('SyncCursorRow')
class SyncCursors extends Table {
  TextColumn get remoteTable => text()();
  DateTimeColumn get lastUpdatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {remoteTable};
}

/// Local changes waiting to be pushed to the server (outbox pattern).
///
/// One row per changed entity: further edits to the same row while it is
/// still waiting are merged into the existing entry, so the base version
/// stays the one the user actually started from.
@DataClassName('OutboxEntry')
class Outbox extends Table {
  /// Idempotency key sent to the server (`change_id`).
  TextColumn get id => text()();
  TextColumn get entityTable => text()();
  TextColumn get rowId => text()();

  /// Work order the change belongs to, for "pending" badges in the UI.
  TextColumn get workOrderId => text().nullable()();

  /// `insert`, `update` or `delete`.
  TextColumn get op => text()();

  /// Changed columns as a JSON object (server column names).
  TextColumn get fields => text()();

  /// Server version the change was made against; null for inserts.
  IntColumn get baseVersion => integer().nullable()();

  DateTimeColumn get createdAt => dateTime()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();

  /// `pending`, `conflict` or `rejected`.
  TextColumn get status => text().withDefault(const Constant('pending'))();
  TextColumn get lastError => text().nullable()();

  /// Server copy of the row when the change conflicted (JSON).
  TextColumn get serverRow => text().nullable()();

  /// Values of the changed columns before the user's first edit (JSON).
  /// With [fields] and the server row this allows a three-way merge.
  TextColumn get baseFields => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
