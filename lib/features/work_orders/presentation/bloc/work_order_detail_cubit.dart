import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/work_order.dart';
import '../../domain/repositories/work_order_repository.dart';

enum WorkOrderDetailStatus { loading, ready, notFound }

final class WorkOrderDetailState extends Equatable {
  const WorkOrderDetailState({
    this.status = WorkOrderDetailStatus.loading,
    this.detail,
  });

  final WorkOrderDetailStatus status;
  final WorkOrderDetail? detail;

  @override
  List<Object?> get props => [status, detail];
}

@injectable
class WorkOrderDetailCubit extends Cubit<WorkOrderDetailState> {
  WorkOrderDetailCubit(this._repository) : super(const WorkOrderDetailState());

  final WorkOrderRepository _repository;
  StreamSubscription<WorkOrderDetail?>? _subscription;

  Future<void> load(String id) async {
    await _subscription?.cancel();
    _subscription = _repository
        .watchDetail(id)
        .listen(
          (detail) => emit(
            detail == null
                ? const WorkOrderDetailState(
                    status: WorkOrderDetailStatus.notFound,
                  )
                : WorkOrderDetailState(
                    status: WorkOrderDetailStatus.ready,
                    detail: detail,
                  ),
          ),
        );
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
