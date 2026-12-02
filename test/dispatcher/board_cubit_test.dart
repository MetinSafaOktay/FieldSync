import 'package:fake_async/fake_async.dart';
import 'package:fieldsync/core/error/failures.dart';
import 'package:fieldsync/dispatcher/presentation/board/board_cubit.dart';
import 'package:fieldsync/features/work_orders/domain/entities/work_order_enums.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_dispatch_repository.dart';

void main() {
  late FakeDispatchRepository repository;

  final orders = [
    boardWorkOrder(id: '1', title: 'Cooler'),
    boardWorkOrder(
      id: '2',
      title: 'Charger',
      customerName: 'Ege Lojistik',
      status: WorkOrderStatus.inProgress,
    ),
    boardWorkOrder(id: '3', title: 'Generator', assigneeId: 't2'),
    boardWorkOrder(id: '4', title: 'Filters', assigneeId: null),
    boardWorkOrder(
      id: '5',
      title: 'Done job',
      status: WorkOrderStatus.completed,
    ),
  ];

  setUp(() => repository = FakeDispatchRepository());
  tearDown(() => repository.close());

  /// Starts a cubit and delivers [orders] as the first board snapshot.
  Future<BoardCubit> started() async {
    final cubit = BoardCubit(repository);
    await cubit.start();
    repository.board.add(orders);
    await pumpEventQueue();
    return cubit;
  }

  test('loads the board and the technicians', () async {
    final cubit = await started();
    expect(cubit.state.status, BoardStatus.ready);
    expect(cubit.state.orders, hasLength(5));
    expect(cubit.state.technicians.map((t) => t.id), ['t1', 't2']);
    await cubit.close();
  });

  test('shows open work orders by default', () async {
    final cubit = await started();
    expect(cubit.state.visible.map((w) => w.id), ['1', '2', '3', '4']);
    await cubit.close();
  });

  test('narrows by status group, assignee and search text', () async {
    final cubit = await started();

    cubit.setView(BoardView.inField);
    expect(cubit.state.visible.map((w) => w.id), ['2']);

    cubit
      ..setView(BoardView.all)
      ..setAssignee(const Unassigned());
    expect(cubit.state.visible.map((w) => w.id), ['4']);

    cubit
      ..setAssignee(const AssignedTo('t1'))
      ..setQuery('ege');
    expect(cubit.state.visible.map((w) => w.id), ['2']);
    await cubit.close();
  });

  test('counts open work orders per assignee', () async {
    final cubit = await started();
    expect(cubit.state.openCountFor(const AnyAssignee()), 4);
    expect(cubit.state.openCountFor(const AssignedTo('t1')), 2);
    expect(cubit.state.openCountFor(const Unassigned()), 1);
    expect(cubit.state.countFor(BoardView.completed), 1);
    await cubit.close();
  });

  test('highlights work orders that changed on the server for a moment', () {
    fakeAsync((async) {
      // Created inside the fake zone so its streams run on fake time.
      final repository = FakeDispatchRepository();
      final cubit = BoardCubit(repository);
      cubit.start();
      async.flushMicrotasks();
      repository.board.add(orders);
      async.flushMicrotasks();
      expect(cubit.state.flashing, isEmpty, reason: 'not on first load');

      repository.board.add([
        orders[0].copyWith(status: WorkOrderStatus.enRoute, version: 2),
        ...orders.skip(1),
      ]);
      async.flushMicrotasks();
      expect(cubit.state.flashing, {'1'});

      async.elapse(const Duration(seconds: 3));
      expect(cubit.state.flashing, isEmpty);
      cubit.close();
      repository.close();
      async.flushMicrotasks();
    });
  });

  test('follows the realtime connection state', () async {
    final cubit = await started();
    repository.live.add(true);
    await pumpEventQueue();
    expect(cubit.state.live, isTrue);
    repository.live.add(false);
    await pumpEventQueue();
    expect(cubit.state.live, isFalse);
    await cubit.close();
  });

  test(
    'a failed first load is a failure, a later one keeps the data',
    () async {
      final cubit = BoardCubit(repository);
      await cubit.start();
      repository.board.addError(const NetworkFailure());
      await pumpEventQueue();
      expect(cubit.state.status, BoardStatus.failure);
      expect(cubit.state.failure, const NetworkFailure());

      repository.board.add(orders);
      await pumpEventQueue();
      expect(cubit.state.status, BoardStatus.ready);
      expect(cubit.state.failure, isNull);

      repository.board.addError(const NetworkFailure());
      await pumpEventQueue();
      expect(cubit.state.status, BoardStatus.ready);
      expect(cubit.state.orders, hasLength(5));
      await cubit.close();
    },
  );

  test(
    'a sign-out overtaken by a new sign-in does not wipe the board',
    () async {
      final cubit = BoardCubit(repository);
      await cubit.start();
      repository.board.add(orders);
      await pumpEventQueue();

      final reset = cubit.reset();
      final restart = cubit.start();
      await Future.wait([reset, restart]);
      repository.board.add(orders);
      repository.live.add(true);
      await pumpEventQueue();

      expect(cubit.state.status, BoardStatus.ready);
      expect(cubit.state.live, isTrue);
      await cubit.close();
    },
  );
}
