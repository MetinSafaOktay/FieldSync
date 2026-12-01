import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/app_user.dart';
import '../../domain/repositories/auth_repository.dart';

final class AuthState extends Equatable {
  const AuthState(this.user);

  final AppUser? user;

  bool get isAuthenticated => user != null;

  @override
  List<Object?> get props => [user];
}

/// App-wide session state; drives router redirects.
@lazySingleton
class AuthCubit extends Cubit<AuthState> {
  AuthCubit(this._repository) : super(AuthState(_repository.currentUser)) {
    _subscription = _repository.watchUser().listen((u) => emit(AuthState(u)));
  }

  final AuthRepository _repository;
  late final StreamSubscription<AppUser?> _subscription;

  Future<void> signOut() async {
    await _repository.signOut();
    emit(const AuthState(null));
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
