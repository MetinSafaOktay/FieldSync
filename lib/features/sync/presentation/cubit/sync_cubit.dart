import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/sync/pull_service.dart';
import '../../../../core/utils/clock.dart';

enum SyncStatus { idle, syncing, failed }

final class SyncState extends Equatable {
  const SyncState({
    this.status = SyncStatus.idle,
    this.lastSyncedAt,
    this.failure,
  });

  final SyncStatus status;
  final DateTime? lastSyncedAt;
  final Failure? failure;

  bool get isOfflineError => failure is NetworkFailure;

  @override
  List<Object?> get props => [status, lastSyncedAt, failure];
}

@lazySingleton
class SyncCubit extends Cubit<SyncState> {
  SyncCubit(this._pull, this._prefs, this._clock)
    : super(SyncState(lastSyncedAt: _readLast(_prefs)));

  static const _lastSyncedKey = 'last_synced_at';

  final PullService _pull;
  final SharedPreferences _prefs;
  final Clock _clock;

  static DateTime? _readLast(SharedPreferences prefs) {
    final raw = prefs.getString(_lastSyncedKey);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> syncNow() async {
    if (state.status == SyncStatus.syncing) return;
    emit(
      SyncState(status: SyncStatus.syncing, lastSyncedAt: state.lastSyncedAt),
    );
    try {
      await _pull.pull();
      final now = _clock.now();
      await _prefs.setString(_lastSyncedKey, now.toIso8601String());
      emit(SyncState(lastSyncedAt: now));
    } on Failure catch (f) {
      emit(
        SyncState(
          status: SyncStatus.failed,
          lastSyncedAt: state.lastSyncedAt,
          failure: f,
        ),
      );
    } catch (e) {
      emit(
        SyncState(
          status: SyncStatus.failed,
          lastSyncedAt: state.lastSyncedAt,
          failure: UnknownFailure(e.toString()),
        ),
      );
    }
  }

  /// Called on sign out together with the local database wipe.
  Future<void> reset() async {
    await _prefs.remove(_lastSyncedKey);
    emit(const SyncState());
  }
}
