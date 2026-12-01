import '../entities/sync_issue.dart';

abstract interface class SyncIssueRepository {
  /// Conflicted and rejected changes, oldest first.
  Stream<List<SyncIssue>> watchIssues();

  /// Re-applies the local values on top of the current server version and
  /// queues them again. Only for issues with `canKeepMine`.
  Future<void> keepMine(String issueId);

  /// Drops the local change; the device already shows the server state.
  Future<void> acceptServer(String issueId);
}
