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
}

/// Incremental pull position per server table.
@DataClassName('SyncCursorRow')
class SyncCursors extends Table {
  TextColumn get remoteTable => text()();
  DateTimeColumn get lastUpdatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {remoteTable};
}
