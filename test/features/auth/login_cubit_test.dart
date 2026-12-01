import 'package:bloc_test/bloc_test.dart';
import 'package:fieldsync/core/error/failures.dart';
import 'package:fieldsync/features/auth/domain/entities/app_user.dart';
import 'package:fieldsync/features/auth/domain/repositories/auth_repository.dart';
import 'package:fieldsync/features/auth/presentation/cubit/login_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late _MockAuthRepository repository;

  setUp(() => repository = _MockAuthRepository());

  void stubSignIn(Future<AppUser> Function() answer) => when(
    () => repository.signIn(
      email: any(named: 'email'),
      password: any(named: 'password'),
    ),
  ).thenAnswer((_) => answer());

  blocTest<LoginCubit, LoginState>(
    'emits success when credentials are accepted',
    setUp: () =>
        stubSignIn(() async => const AppUser(id: 'u1', email: 'a@b.test')),
    build: () => LoginCubit(repository),
    act: (c) => c.submit(email: 'a@b.test', password: 'pw'),
    expect: () => const [
      LoginState(status: LoginStatus.submitting),
      LoginState(status: LoginStatus.success),
    ],
  );

  blocTest<LoginCubit, LoginState>(
    'exposes the failure so the page can explain it',
    setUp: () => stubSignIn(() => throw const InvalidCredentialsFailure()),
    build: () => LoginCubit(repository),
    act: (c) => c.submit(email: 'a@b.test', password: 'wrong'),
    expect: () => const [
      LoginState(status: LoginStatus.submitting),
      LoginState(
        status: LoginStatus.failure,
        failure: InvalidCredentialsFailure(),
      ),
    ],
  );
}
