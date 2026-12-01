import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';

import '../database/app_database.dart';
import 'outbox_writer.dart';
import 'pull_service.dart';
import 'push_service.dart';

final class SyncResult {
  const SyncResult({required this.push, required this.pull});

  final PushResult push;
  final PullResult pull;
}

/// Outbox counts shown in the UI.
final class OutboxSummary {
  const OutboxSummary({this.pending = 0, this.needsAttention = 0});

  /// Waiting to be sent.
  final int pending;

  /// Conflicted or rejected; the user has to look at them.
  final int needsAttention;
}

/// One sync round: push local changes first, then pull. Pushing first means
/// the pull already sees the server versions our own changes produced.
@lazySingleton
class SyncEngine {
  SyncEngine(this._db, this._push, this._pull);

  final AppDatabase _db;
  final PushService _push;
  final PullService _pull;

  Future<SyncResult>? _running;

  Future<SyncResult> sync() => _running ??= _sync().whenComplete(() {
    _running = null;
  });

  Future<SyncResult> _sync() async {
    final push = await _push.push();
    final pull = await _pull.pull();
    return SyncResult(push: push, pull: pull);
  }

  Stream<OutboxSummary> watchOutbox() {
    final count = _db.outbox.id.count();
    final query = _db.selectOnly(_db.outbox)
      ..addColumns([_db.outbox.status, count])
      ..groupBy([_db.outbox.status]);
    return query.watch().map((rows) {
      var pending = 0;
      var attention = 0;
      for (final r in rows) {
        final n = r.read(count) ?? 0;
        if (r.read(_db.outbox.status) == OutboxStatus.pending) {
          pending += n;
        } else {
          attention += n;
        }
      }
      return OutboxSummary(pending: pending, needsAttention: attention);
    });
  }
}
