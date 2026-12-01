import 'dart:async';
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/work_order.dart';
import '../../domain/entities/work_order_enums.dart';
import '../../domain/repositories/work_order_repository.dart';

enum WorkOrderDetailStatus { loading, ready, notFound }

final class WorkOrderDetailState extends Equatable {
  const WorkOrderDetailState({
    this.status = WorkOrderDetailStatus.loading,
    this.detail,
    this.actionFailure,
    this.failureSeq = 0,
  });

  final WorkOrderDetailStatus status;
  final WorkOrderDetail? detail;

  /// Last failed action, shown once by the page (see [failureSeq]).
  final Failure? actionFailure;

  /// Increases with every failure so the same failure twice is still noticed.
  final int failureSeq;

  WorkOrderDetailState copyWith({
    WorkOrderDetailStatus? status,
    WorkOrderDetail? Function()? detail,
    Failure? actionFailure,
    int? failureSeq,
  }) => WorkOrderDetailState(
    status: status ?? this.status,
    detail: detail != null ? detail() : this.detail,
    actionFailure: actionFailure ?? this.actionFailure,
    failureSeq: failureSeq ?? this.failureSeq,
  );

  @override
  List<Object?> get props => [status, detail, actionFailure, failureSeq];
}

@injectable
class WorkOrderDetailCubit extends Cubit<WorkOrderDetailState> {
  WorkOrderDetailCubit(this._repository) : super(const WorkOrderDetailState());

  final WorkOrderRepository _repository;
  StreamSubscription<WorkOrderDetail?>? _subscription;
  String? _id;

  Future<void> load(String id) async {
    _id = id;
    await _subscription?.cancel();
    _subscription = _repository
        .watchDetail(id)
        .listen(
          (detail) => emit(
            state.copyWith(
              status: detail == null
                  ? WorkOrderDetailStatus.notFound
                  : WorkOrderDetailStatus.ready,
              detail: () => detail,
            ),
          ),
        );
  }

  Future<void> advanceStatus() => _run(() => _repository.advanceStatus(_id!));

  Future<void> setChecklistItemDone(String itemId, {required bool done}) =>
      _run(() => _repository.setChecklistItemDone(itemId, done: done));

  /// Returns whether the note was saved, so the page can clear its field.
  Future<bool> addNote(String body) =>
      _run(() => _repository.addNote(_id!, body));

  Future<bool> addAttachment(AttachmentKind kind, Uint8List bytes) =>
      _run(() => _repository.addAttachment(_id!, kind, bytes));

  Future<bool> _run(Future<void> Function() action) async {
    try {
      await action();
      return true;
    } on Failure catch (f) {
      emit(state.copyWith(actionFailure: f, failureSeq: state.failureSeq + 1));
      return false;
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
