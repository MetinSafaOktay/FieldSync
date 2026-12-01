import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:workmanager/workmanager.dart';

import '../../features/auth/domain/repositories/auth_repository.dart';
import '../error/failures.dart';
import '../sync/sync_engine.dart';

/// Unique name of the periodic task. On iOS it is also the BGTaskScheduler
/// identifier listed under `BGTaskSchedulerPermittedIdentifiers`.
const backgroundSyncTask = 'io.github.metinsafaoktay.fieldsync.sync';

/// One background sync run, independent of the scheduling plugin.
@injectable
class BackgroundSyncJob {
  BackgroundSyncJob(this._auth, this._engine);

  final AuthRepository _auth;
  final SyncEngine _engine;

  /// Returns false to ask the OS to retry later (no connection), true when
  /// the run is done, also when there was nothing to do.
  Future<bool> run() async {
    if (_auth.currentUser == null) return true;
    try {
      await _engine.sync();
      return true;
    } on NetworkFailure {
      return false;
    } catch (e, s) {
      // Retrying will not fix a bug; keep the OS from backing off forever.
      debugPrint('background sync failed: $e\n$s');
      return true;
    }
  }
}

/// Turns the periodic background sync on and off.
abstract interface class BackgroundSyncScheduler {
  Future<void> enable();
  Future<void> disable();
}

@LazySingleton(as: BackgroundSyncScheduler)
class WorkmanagerSyncScheduler implements BackgroundSyncScheduler {
  @override
  Future<void> enable() async {
    if (kIsWeb) return;
    try {
      await Workmanager().registerPeriodicTask(
        backgroundSyncTask,
        backgroundSyncTask,
        // Android's minimum; iOS decides on its own when to run.
        frequency: const Duration(minutes: 15),
        initialDelay: const Duration(minutes: 15),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } catch (e) {
      // Background sync is an optimisation; the app syncs in the foreground.
      debugPrint('could not schedule background sync: $e');
    }
  }

  @override
  Future<void> disable() async {
    if (kIsWeb) return;
    try {
      await Workmanager().cancelByUniqueName(backgroundSyncTask);
    } catch (e) {
      debugPrint('could not cancel background sync: $e');
    }
  }
}
