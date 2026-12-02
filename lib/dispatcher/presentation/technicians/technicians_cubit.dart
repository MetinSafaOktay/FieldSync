import 'dart:math';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failures.dart';
import '../../domain/entities/dispatch_entities.dart';
import '../../domain/repositories/dispatch_repository.dart';

enum TechniciansStatus { loading, ready, failure }

final class TechniciansState extends Equatable {
  const TechniciansState({
    this.status = TechniciansStatus.loading,
    this.accounts = const [],
    this.busy = false,
    this.failure,
    this.actionFailure,
  });

  final TechniciansStatus status;
  final List<TechnicianAccount> accounts;

  /// An account change is running.
  final bool busy;

  /// Loading the list failed.
  final Failure? failure;

  /// The last account change failed.
  final Failure? actionFailure;

  TechniciansState copyWith({
    TechniciansStatus? status,
    List<TechnicianAccount>? accounts,
    bool? busy,
    Failure? failure,
    Failure? actionFailure,
  }) => TechniciansState(
    status: status ?? this.status,
    accounts: accounts ?? this.accounts,
    busy: busy ?? this.busy,
    failure: failure,
    actionFailure: actionFailure,
  );

  @override
  List<Object?> get props => [status, accounts, busy, failure, actionFailure];
}

/// Technician accounts: list, create, edit, (de)activate, reset password.
/// Every change reloads the list, which also refreshes the open work order
/// counts.
class TechniciansCubit extends Cubit<TechniciansState> {
  TechniciansCubit(this._repository) : super(const TechniciansState());

  final DispatchRepository _repository;

  static const minPasswordLength = 8;

  Future<void> load() async {
    try {
      final accounts = await _repository.technicianAccounts();
      emit(state.copyWith(status: TechniciansStatus.ready, accounts: accounts));
    } on Failure catch (f) {
      emit(state.copyWith(status: TechniciansStatus.failure, failure: f));
    }
  }

  /// Forgets the last action's error, e.g. when a dialog opens.
  void clearError() {
    if (state.actionFailure != null) emit(state.copyWith());
  }

  Future<bool> create(NewTechnician technician) =>
      _run(() => _repository.createTechnician(technician));

  Future<bool> update(
    TechnicianAccount account, {
    required String fullName,
    String? phone,
  }) => _run(
    () => _repository.updateTechnician(
      account.id,
      account.version,
      fullName: fullName,
      phone: phone,
    ),
  );

  Future<bool> setActive(TechnicianAccount account, {required bool active}) =>
      _run(() => _repository.setTechnicianActive(account.id, active: active));

  Future<bool> resetPassword(TechnicianAccount account, String password) =>
      _run(() => _repository.resetTechnicianPassword(account.id, password));

  Future<bool> _run(Future<void> Function() action) async {
    if (state.busy) return false;
    emit(state.copyWith(busy: true));
    try {
      await action();
      emit(state.copyWith(busy: false));
      await load();
      return true;
    } on Failure catch (f) {
      emit(state.copyWith(busy: false, actionFailure: f));
      // A stale edit: show the current values.
      if (f is StaleWriteFailure) await load();
      return false;
    }
  }

  /// A first password the office can read out or send: no look-alike
  /// characters such as 0/O or 1/l.
  static String generatePassword([Random? random]) {
    const alphabet = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789';
    final r = random ?? Random.secure();
    final chars = [
      for (var i = 0; i < 12; i++) alphabet[r.nextInt(alphabet.length)],
    ];
    // Groups of four are easier to type from a note.
    return [
      chars.sublist(0, 4).join(),
      chars.sublist(4, 8).join(),
      chars.sublist(8).join(),
    ].join('-');
  }
}
