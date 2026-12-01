import 'package:fieldsync/core/background/background_sync.dart';
import 'package:fieldsync/core/error/failures.dart';
import 'package:fieldsync/features/auth/domain/entities/app_user.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/test_dependencies.dart';

void main() {
  late MockSyncEngine engine;

  setUp(() {
    engine = MockSyncEngine();
    when(engine.sync).thenAnswer((_) async => emptySync);
  });

  BackgroundSyncJob job({bool signedIn = true}) => BackgroundSyncJob(
    FakeAuthRepository(
      signedIn ? const AppUser(id: 'tech-1', email: 't@f.test') : null,
    ),
    engine,
  );

  test('syncs for a signed-in user', () async {
    expect(await job().run(), isTrue);
    verify(engine.sync).called(1);
  });

  test('does nothing after sign out', () async {
    expect(await job(signedIn: false).run(), isTrue);
    verifyNever(engine.sync);
  });

  test('asks the OS to retry when the server is unreachable', () async {
    when(engine.sync).thenThrow(const NetworkFailure('offline'));
    expect(await job().run(), isFalse);
  });

  test('does not retry forever on unexpected errors', () async {
    when(engine.sync).thenThrow(StateError('bug'));
    expect(await job().run(), isTrue);
  });
}
