import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:fieldsync/core/error/failures.dart';
import 'package:fieldsync/core/sync/sync_engine.dart';
import 'package:fieldsync/features/sync/presentation/cubit/sync_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/test_dependencies.dart';

void main() {
  final now = DateTime(2026, 12, 1, 9, 30);
  late MockSyncEngine engine;
  late FakeConnectivity connectivity;
  late FakeBackgroundScheduler background;
  late StreamController<OutboxSummary> outbox;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    engine = MockSyncEngine();
    connectivity = FakeConnectivity();
    background = FakeBackgroundScheduler();
    outbox = StreamController<OutboxSummary>.broadcast();
    when(engine.sync).thenAnswer((_) async => emptySync);
    when(engine.watchOutbox).thenAnswer((_) => outbox.stream);
  });

  tearDown(() => outbox.close());

  // Default debounce of two seconds.
  SyncCubit build() =>
      SyncCubit(engine, prefs, FixedClock(now), connectivity, background);

  test('a successful sync records its time', () async {
    final cubit = build();
    await cubit.syncNow();

    expect(cubit.state.status, SyncStatus.idle);
    expect(cubit.state.lastSyncedAt, now);
    expect(prefs.getString('last_synced_at'), isNotNull);
    await cubit.close();
  });

  test(
    'without a network it fails fast and does not call the server',
    () async {
      connectivity.online = false;
      final cubit = build();

      await cubit.syncNow();

      expect(cubit.state.status, SyncStatus.failed);
      expect(cubit.state.isOfflineError, isTrue);
      verifyNever(engine.sync);
      await cubit.close();
    },
  );

  test('server errors keep the previous sync time', () async {
    await prefs.setString('last_synced_at', '2026-12-01T08:00:00.000');
    when(engine.sync).thenThrow(const NetworkFailure('timeout'));
    final cubit = build();

    await cubit.syncNow();

    expect(cubit.state.status, SyncStatus.failed);
    expect(cubit.state.lastSyncedAt, DateTime(2026, 12, 1, 8));
    await cubit.close();
  });

  test('syncs when the network comes back', () async {
    final cubit = build();
    await cubit.start();
    clearInteractions(engine);

    connectivity.set(true);
    await Future<void>.delayed(Duration.zero);

    verify(engine.sync).called(1);
    await cubit.close();
  });

  test('local edits trigger a sync after a short pause', () {
    fakeAsync((async) {
      final cubit = build();
      unawaited(cubit.start());
      async.flushMicrotasks();
      clearInteractions(engine);

      // Three quick edits -> one sync.
      for (var i = 1; i <= 3; i++) {
        outbox.add(OutboxSummary(pending: i));
        async.elapse(const Duration(milliseconds: 500));
      }
      verifyNever(engine.sync);

      async.elapse(const Duration(seconds: 2));
      verify(engine.sync).called(1);
      expect(cubit.state.pending, 3);

      unawaited(cubit.close());
      async.flushMicrotasks();
    });
  });

  test('reset stops automatic syncing and clears state', () async {
    await prefs.setString('last_synced_at', '2026-12-01T08:00:00.000');
    final cubit = build();
    await cubit.start();
    await cubit.reset();
    clearInteractions(engine);

    connectivity.set(true);
    await Future<void>.delayed(Duration.zero);

    verifyNever(engine.sync);
    expect(cubit.state, const SyncState());
    expect(prefs.getString('last_synced_at'), isNull);
    await cubit.close();
  });

  test(
    'signing in schedules background sync, signing out cancels it',
    () async {
      final cubit = build();

      await cubit.start();
      expect(background.enabled, isTrue);

      await cubit.reset();
      expect(background.enabled, isFalse);
      await cubit.close();
    },
  );
}
