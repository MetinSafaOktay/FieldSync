import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';

import '../database/app_database.dart';
import '../error/failures.dart';
import '../files/local_file_store.dart';
import '../files/remote_file_store.dart';
import 'outbox_writer.dart';

/// Uploads photos and signatures captured on the device.
///
/// Files travel separately from the outbox: a large photo never holds back
/// status changes or checklist ticks. The outbox entry that creates the
/// attachment row is only sent once its file is in storage (see
/// `PushService`), and the server refuses rows without a file anyway.
@lazySingleton
class UploadService {
  UploadService(this._db, this._local, this._remote);

  final AppDatabase _db;
  final LocalFileStore _local;
  final RemoteFileStore _remote;

  /// Returns how many files were uploaded. Network errors propagate and
  /// leave the remaining files for the next round.
  Future<int> upload() async {
    final waiting =
        await (_db.select(_db.attachments)
              ..where((a) => a.uploaded.equals(false) & a.localPath.isNotNull())
              ..orderBy([(a) => OrderingTerm.asc(a.capturedAt)]))
            .get();

    var uploaded = 0;
    for (final a in waiting) {
      try {
        final bytes = await _local.read(a.localPath!);
        await _remote.upload(a.storagePath, bytes, a.mimeType);
      } on NetworkFailure {
        rethrow;
      } catch (e) {
        // Will not succeed by retrying (file gone, refused by storage):
        // surface it as a sync issue instead of retrying forever.
        await (_db.update(_db.outbox)..where(
              (o) =>
                  o.entityTable.equals('attachments') &
                  o.rowId.equals(a.id) &
                  o.status.equals(OutboxStatus.pending),
            ))
            .write(
              OutboxCompanion(
                status: const Value(OutboxStatus.rejected),
                lastError: Value('upload failed: $e'),
              ),
            );
        continue;
      }
      await (_db.update(_db.attachments)..where((t) => t.id.equals(a.id)))
          .write(const AttachmentsCompanion(uploaded: Value(true)));
      uploaded++;
    }
    return uploaded;
  }
}
