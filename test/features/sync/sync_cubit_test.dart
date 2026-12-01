import 'package:bloc_test/bloc_test.dart';
import 'package:fieldsync/core/error/failures.dart';
import 'package:fieldsync/core/sync/pull_service.dart';
import 'package:fieldsync/features/sync/presentation/cubit/sync_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/test_dependencies.dart';

void main() {
  final now = DateTime(2026, 12, 1, 9, 30);
  late MockPullService pull;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    pull = MockPullService();
  });

  SyncCubit build() => SyncCubit(pull, prefs, FixedClock(now));

  blocTest<SyncCubit, SyncState>(
    'records the time of a successful sync',
    setUp: () => when(
      pull.pull,
    ).thenAnswer((_) async => const PullResult(rowsApplied: 3, rowsPruned: 0)),
    build: build,
    act: (c) => c.syncNow(),
    expect: () => [
      const SyncState(status: SyncStatus.syncing),
      SyncState(lastSyncedAt: now),
    ],
    verify: (_) => expect(prefs.getString('last_synced_at'), isNotNull),
  );

  blocTest<SyncCubit, SyncState>(
    'keeps the previous sync time when offline',
    setUp: () async {
      await prefs.setString('last_synced_at', '2026-12-01T08:00:00.000');
      when(pull.pull).thenThrow(const NetworkFailure());
    },
    build: build,
    act: (c) => c.syncNow(),
    verify: (c) {
      expect(c.state.status, SyncStatus.failed);
      expect(c.state.isOfflineError, isTrue);
      expect(c.state.lastSyncedAt, DateTime(2026, 12, 1, 8));
    },
  );

  blocTest<SyncCubit, SyncState>(
    'reset forgets the last sync',
    setUp: () async =>
        prefs.setString('last_synced_at', '2026-12-01T08:00:00.000'),
    build: build,
    act: (c) => c.reset(),
    expect: () => [const SyncState()],
    verify: (_) => expect(prefs.getString('last_synced_at'), isNull),
  );
}
