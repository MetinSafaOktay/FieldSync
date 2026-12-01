import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failures.dart';
import '../../../features/work_orders/domain/entities/work_order_enums.dart';
import '../../domain/entities/dispatch_entities.dart';
import '../../domain/repositories/dispatch_repository.dart';

final class DetailsState extends Equatable {
  const DetailsState({
    this.details,
    this.loadFailure,
    this.busy = false,
    this.actionFailure,
  });

  /// Null until the first load completes.
  final WorkOrderDetails? details;
  final Failure? loadFailure;

  /// An action (cancel, checklist edit...) is running.
  final bool busy;

  /// The last action failed; shown once.
  final Failure? actionFailure;

  @override
  List<Object?> get props => [details, loadFailure, busy, actionFailure];
}

/// Live child rows of one work order plus the office's actions on it.
class DetailsCubit extends Cubit<DetailsState> {
  DetailsCubit(this._repository, this.workOrderId)
    : super(const DetailsState()) {
    _subscription = _repository
        .watchDetails(workOrderId)
        .listen(
          (d) => emit(
            DetailsState(
              details: d,
              busy: state.busy,
              actionFailure: state.actionFailure,
            ),
          ),
          onError: (Object e) => emit(
            DetailsState(
              details: state.details,
              loadFailure: e is Failure ? e : UnknownFailure(e.toString()),
              busy: state.busy,
            ),
          ),
        );
  }

  final DispatchRepository _repository;
  final String workOrderId;
  late final StreamSubscription<WorkOrderDetails> _subscription;

  Future<bool> cancelWorkOrder(int version) => _run(
    () =>
        _repository.setStatus(workOrderId, version, WorkOrderStatus.cancelled),
  );

  Future<bool> reopen(int version) => _run(
    () => _repository.setStatus(workOrderId, version, WorkOrderStatus.assigned),
  );

  Future<bool> addChecklistItem(String label) {
    if (label.trim().isEmpty) return Future.value(false);
    return _run(() => _repository.addChecklistItem(workOrderId, label));
  }

  Future<bool> removeChecklistItem(String itemId) =>
      _run(() => _repository.removeChecklistItem(itemId));

  Future<bool> _run(Future<void> Function() action) async {
    emit(DetailsState(details: state.details, busy: true));
    try {
      await action();
      emit(DetailsState(details: state.details));
      return true;
    } on Failure catch (f) {
      emit(DetailsState(details: state.details, actionFailure: f));
      return false;
    }
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
