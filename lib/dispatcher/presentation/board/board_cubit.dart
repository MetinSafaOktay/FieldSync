import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failures.dart';
import '../../../features/work_orders/domain/entities/work_order_enums.dart';
import '../../domain/entities/dispatch_entities.dart';
import '../../domain/repositories/dispatch_repository.dart';

/// Status groups shown as tabs on the board.
enum BoardView {
  open,
  inField,
  completed,
  cancelled,
  all;

  bool matches(WorkOrderStatus s) => switch (this) {
    open => !s.isClosed,
    inField => s == WorkOrderStatus.enRoute || s == WorkOrderStatus.inProgress,
    completed => s == WorkOrderStatus.completed,
    cancelled => s == WorkOrderStatus.cancelled,
    all => true,
  };
}

/// Which assignee the board is narrowed to.
sealed class AssigneeFilter extends Equatable {
  const AssigneeFilter();

  bool matches(BoardWorkOrder w);

  @override
  List<Object?> get props => [];
}

final class AnyAssignee extends AssigneeFilter {
  const AnyAssignee();

  @override
  bool matches(BoardWorkOrder w) => true;
}

final class Unassigned extends AssigneeFilter {
  const Unassigned();

  @override
  bool matches(BoardWorkOrder w) => w.isUnassigned;
}

final class AssignedTo extends AssigneeFilter {
  const AssignedTo(this.technicianId);

  final String technicianId;

  @override
  bool matches(BoardWorkOrder w) => w.assigneeId == technicianId;

  @override
  List<Object?> get props => [technicianId];
}

enum BoardStatus { loading, ready, failure }

final class BoardState extends Equatable {
  const BoardState({
    this.status = BoardStatus.loading,
    this.orders = const [],
    this.technicians = const [],
    this.view = BoardView.open,
    this.assignee = const AnyAssignee(),
    this.query = '',
    this.live = false,
    this.flashing = const {},
    this.failure,
  });

  final BoardStatus status;
  final List<BoardWorkOrder> orders;
  final List<Technician> technicians;
  final BoardView view;
  final AssigneeFilter assignee;
  final String query;

  /// The realtime connection is up, so the board updates by itself.
  final bool live;

  /// Work orders that just changed on the server, highlighted briefly.
  final Set<String> flashing;
  final Failure? failure;

  List<BoardWorkOrder> get visible {
    final q = query.trim().toLowerCase();
    return [
      for (final w in orders)
        if (view.matches(w.status) &&
            assignee.matches(w) &&
            (q.isEmpty ||
                w.number.toLowerCase().contains(q) ||
                w.title.toLowerCase().contains(q) ||
                w.customerName.toLowerCase().contains(q) ||
                w.customerAddress.toLowerCase().contains(q)))
          w,
    ];
  }

  int countFor(BoardView v) =>
      orders.where((w) => v.matches(w.status) && assignee.matches(w)).length;

  /// Open work orders per assignee, for the sidebar.
  int openCountFor(AssigneeFilter filter) =>
      orders.where((w) => !w.status.isClosed && filter.matches(w)).length;

  BoardWorkOrder? byId(String? id) =>
      id == null ? null : orders.where((w) => w.id == id).firstOrNull;

  Technician? technician(String? id) =>
      id == null ? null : technicians.where((t) => t.id == id).firstOrNull;

  BoardState copyWith({
    BoardStatus? status,
    List<BoardWorkOrder>? orders,
    List<Technician>? technicians,
    BoardView? view,
    AssigneeFilter? assignee,
    String? query,
    bool? live,
    Set<String>? flashing,
    Failure? Function()? failure,
  }) => BoardState(
    status: status ?? this.status,
    orders: orders ?? this.orders,
    technicians: technicians ?? this.technicians,
    view: view ?? this.view,
    assignee: assignee ?? this.assignee,
    query: query ?? this.query,
    live: live ?? this.live,
    flashing: flashing ?? this.flashing,
    failure: failure != null ? failure() : this.failure,
  );

  @override
  List<Object?> get props => [
    status,
    orders,
    technicians,
    view,
    assignee,
    query,
    live,
    flashing,
    failure,
  ];
}

class BoardCubit extends Cubit<BoardState> {
  BoardCubit(
    this._repository, {
    this.flashDuration = const Duration(seconds: 3),
  }) : super(const BoardState());

  final DispatchRepository _repository;
  final Duration flashDuration;
  final _subscriptions = <StreamSubscription<Object?>>[];
  final _flashTimers = <String, Timer>{};

  /// Bumped by every start/reset; a call that was overtaken by a newer one
  /// while it waited (sign-out quickly followed by sign-in) gives up.
  int _generation = 0;

  Future<void> start() async {
    final generation = ++_generation;
    await _stop();
    if (generation != _generation || isClosed) return;
    _subscriptions
      ..add(
        _repository.watchBoard().listen(
          _onOrders,
          onError: (Object e) => emit(
            state.copyWith(
              status: state.orders.isEmpty ? BoardStatus.failure : null,
              failure: () => e is Failure ? e : UnknownFailure(e.toString()),
            ),
          ),
        ),
      )
      ..add(
        _repository.watchLive().listen((l) => emit(state.copyWith(live: l))),
      );
    await loadTechnicians();
  }

  Future<void> loadTechnicians() async {
    try {
      emit(state.copyWith(technicians: await _repository.technicians()));
    } on Failure catch (f) {
      emit(state.copyWith(failure: () => f));
    }
  }

  void _onOrders(List<BoardWorkOrder> orders) {
    final changed = state.status == BoardStatus.ready
        ? _changedIds(state.orders, orders)
        : const <String>{};
    emit(
      state.copyWith(
        status: BoardStatus.ready,
        orders: orders,
        flashing: {...state.flashing, ...changed},
        failure: () => null,
      ),
    );
    for (final id in changed) {
      _flashTimers[id]?.cancel();
      _flashTimers[id] = Timer(flashDuration, () {
        _flashTimers.remove(id);
        if (!isClosed) {
          emit(state.copyWith(flashing: {...state.flashing}..remove(id)));
        }
      });
    }
  }

  static Set<String> _changedIds(
    List<BoardWorkOrder> before,
    List<BoardWorkOrder> after,
  ) {
    final old = {for (final w in before) w.id: w};
    return {
      for (final w in after)
        if (old[w.id] != w) w.id,
    };
  }

  /// Stops listening and forgets everything, e.g. on sign-out.
  Future<void> reset() async {
    final generation = ++_generation;
    await _stop();
    if (generation != _generation || isClosed) return;
    for (final t in _flashTimers.values) {
      t.cancel();
    }
    _flashTimers.clear();
    emit(const BoardState());
  }

  /// Starts over after a failed first load.
  Future<void> retry() async {
    emit(state.copyWith(status: BoardStatus.loading, failure: () => null));
    await start();
  }

  Future<void> _stop() async {
    // Detach first: an overlapping start/reset may run _stop concurrently.
    final subscriptions = List.of(_subscriptions);
    _subscriptions.clear();
    for (final s in subscriptions) {
      await s.cancel();
    }
  }

  void setView(BoardView view) => emit(state.copyWith(view: view));

  void setAssignee(AssigneeFilter filter) =>
      emit(state.copyWith(assignee: filter));

  void setQuery(String query) => emit(state.copyWith(query: query));

  @override
  Future<void> close() async {
    await _stop();
    for (final t in _flashTimers.values) {
      t.cancel();
    }
    return super.close();
  }
}
