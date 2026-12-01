import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/background/background_sync.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/network/connectivity_service.dart';
import '../../../../core/sync/sync_engine.dart';
import '../../../../core/utils/clock.dart';

enum SyncStatus { idle, syncing, failed }

final class SyncState extends Equatable {
  const SyncState({
    this.status = SyncStatus.idle,
    this.lastSyncedAt,
    this.failure,
    this.pending = 0,
    this.needsAttention = 0,
  });

  final SyncStatus status;
  final DateTime? lastSyncedAt;
  final Failure? failure;

  /// Local changes not yet on the server.
  final int pending;

  /// Changes the server did not accept (conflict or rejected).
  final int needsAttention;

  bool get isOfflineError => failure is NetworkFailure;

  SyncState copyWith({
    SyncStatus? status,
    DateTime? lastSyncedAt,
    Failure? Function()? failure,
    int? pending,
    int? needsAttention,
  }) => SyncState(
    status: status ?? this.status,
    lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    failure: failure != null ? failure() : this.failure,
    pending: pending ?? this.pending,
    needsAttention: needsAttention ?? this.needsAttention,
  );

  @override
  List<Object?> get props => [
    status,
    lastSyncedAt,
    failure,
    pending,
    needsAttention,
  ];
}

/// Drives synchronisation: on demand, when the network comes back and
/// shortly after local edits.
@lazySingleton
class SyncCubit extends Cubit<SyncState> {
  SyncCubit(
    this._engine,
    this._prefs,
    this._clock,
    this._connectivity,
    this._background, {
    @ignoreParam Duration debounce = const Duration(seconds: 2),
  }) : _debounce = debounce,
       super(SyncState(lastSyncedAt: _readLast(_prefs)));

  static const _lastSyncedKey = 'last_synced_at';

  final SyncEngine _engine;
  final SharedPreferences _prefs;
  final Clock _clock;
  final ConnectivityService _connectivity;
  final BackgroundSyncScheduler _background;
  final Duration _debounce;

  StreamSubscription<OutboxSummary>? _outboxSub;
  StreamSubscription<bool>? _onlineSub;
  Timer? _debounceTimer;
  bool _active = false;

  static DateTime? _readLast(SharedPreferences prefs) {
    final raw = prefs.getString(_lastSyncedKey);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  /// Starts automatic syncing for a signed-in user and syncs once.
  Future<void> start() async {
    if (_active) return syncNow();
    _active = true;
    // Keeps the outbox draining while the app is closed.
    await _background.enable();
    _outboxSub = _engine.watchOutbox().listen((o) {
      final grew = o.pending > state.pending;
      emit(
        state.copyWith(pending: o.pending, needsAttention: o.needsAttention),
      );
      if (grew) _scheduleSync();
    });
    _onlineSub = _connectivity.watchOnline().listen((online) {
      if (online) syncNow();
    });
    await syncNow();
  }

  void _scheduleSync() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounce, syncNow);
  }

  Future<void> syncNow() async {
    if (state.status == SyncStatus.syncing) return;
    _debounceTimer?.cancel();
    if (!await _connectivity.isOnline()) {
      emit(
        state.copyWith(
          status: SyncStatus.failed,
          failure: () => const NetworkFailure('no network interface'),
        ),
      );
      return;
    }
    emit(state.copyWith(status: SyncStatus.syncing, failure: () => null));
    try {
      await _engine.sync();
      final now = _clock.now();
      await _prefs.setString(_lastSyncedKey, now.toIso8601String());
      emit(state.copyWith(status: SyncStatus.idle, lastSyncedAt: now));
    } on Failure catch (f) {
      emit(state.copyWith(status: SyncStatus.failed, failure: () => f));
    } catch (e) {
      emit(
        state.copyWith(
          status: SyncStatus.failed,
          failure: () => UnknownFailure(e.toString()),
        ),
      );
    }
  }

  /// Stops automatic syncing and forgets sync state (sign out).
  Future<void> reset() async {
    await _stopListening();
    await _background.disable();
    await _prefs.remove(_lastSyncedKey);
    emit(const SyncState());
  }

  Future<void> _stopListening() async {
    _active = false;
    _debounceTimer?.cancel();
    await _outboxSub?.cancel();
    await _onlineSub?.cancel();
    _outboxSub = null;
    _onlineSub = null;
  }

  @override
  Future<void> close() async {
    await _stopListening();
    return super.close();
  }
}
