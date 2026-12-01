import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/repositories/auth_repository.dart';

enum LoginStatus { idle, submitting, success, failure }

final class LoginState extends Equatable {
  const LoginState({this.status = LoginStatus.idle, this.failure});

  final LoginStatus status;
  final Failure? failure;

  @override
  List<Object?> get props => [status, failure];
}

@injectable
class LoginCubit extends Cubit<LoginState> {
  LoginCubit(this._repository) : super(const LoginState());

  final AuthRepository _repository;

  Future<void> submit({required String email, required String password}) async {
    if (state.status == LoginStatus.submitting) return;
    emit(const LoginState(status: LoginStatus.submitting));
    try {
      await _repository.signIn(email: email, password: password);
      emit(const LoginState(status: LoginStatus.success));
    } on Failure catch (f) {
      emit(LoginState(status: LoginStatus.failure, failure: f));
    }
  }
}
