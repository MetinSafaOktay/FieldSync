import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/utils/clock.dart';
import '../../domain/entities/work_order.dart';
import '../../domain/repositories/work_order_repository.dart';

enum WorkOrderFilter { today, open, done }

sealed class WorkOrdersEvent {
  const WorkOrdersEvent();
}

final class WorkOrdersStarted extends WorkOrdersEvent {
  const WorkOrdersStarted();
}

final class WorkOrdersFilterChanged extends WorkOrdersEvent {
  const WorkOrdersFilterChanged(this.filter);
  final WorkOrderFilter filter;
}

final class WorkOrdersQueryChanged extends WorkOrdersEvent {
  const WorkOrdersQueryChanged(this.query);
  final String query;
}

enum WorkOrdersStatus { loading, ready, failure }

final class WorkOrdersState extends Equatable {
  const WorkOrdersState({
    required this.today,
    this.status = WorkOrdersStatus.loading,
    this.all = const [],
    this.filter = WorkOrderFilter.today,
    this.query = '',
  });

  final WorkOrdersStatus status;
  final List<WorkOrder> all;
  final WorkOrderFilter filter;
  final String query;

  /// Local calendar day used by the "today" filter.
  final DateTime today;

  List<WorkOrder> get visible {
    final q = query.trim().toLowerCase();
    return all.where((w) {
      final matchesFilter = switch (filter) {
        WorkOrderFilter.today => _isToday(w.scheduledStart),
        WorkOrderFilter.open => !w.status.isClosed,
        WorkOrderFilter.done => w.status.isClosed,
      };
      if (!matchesFilter) return false;
      if (q.isEmpty) return true;
      return w.number.toLowerCase().contains(q) ||
          w.title.toLowerCase().contains(q) ||
          w.customer.name.toLowerCase().contains(q) ||
          w.customer.address.toLowerCase().contains(q);
    }).toList();
  }

  bool _isToday(DateTime? start) {
    if (start == null) return false;
    final local = start.toLocal();
    return local.year == today.year &&
        local.month == today.month &&
        local.day == today.day;
  }

  WorkOrdersState copyWith({
    WorkOrdersStatus? status,
    List<WorkOrder>? all,
    WorkOrderFilter? filter,
    String? query,
  }) => WorkOrdersState(
    today: today,
    status: status ?? this.status,
    all: all ?? this.all,
    filter: filter ?? this.filter,
    query: query ?? this.query,
  );

  @override
  List<Object?> get props => [status, all, filter, query, today];
}

@injectable
class WorkOrdersBloc extends Bloc<WorkOrdersEvent, WorkOrdersState> {
  WorkOrdersBloc(this._repository, Clock clock)
    : super(WorkOrdersState(today: clock.now())) {
    on<WorkOrdersStarted>(_onStarted);
    on<WorkOrdersFilterChanged>(
      (e, emit) => emit(state.copyWith(filter: e.filter)),
    );
    on<WorkOrdersQueryChanged>(
      (e, emit) => emit(state.copyWith(query: e.query)),
    );
  }

  final WorkOrderRepository _repository;

  Future<void> _onStarted(
    WorkOrdersStarted event,
    Emitter<WorkOrdersState> emit,
  ) => emit.forEach<List<WorkOrder>>(
    _repository.watchAll(),
    onData: (list) => state.copyWith(status: WorkOrdersStatus.ready, all: list),
    onError: (_, _) => state.copyWith(status: WorkOrdersStatus.failure),
  );
}
