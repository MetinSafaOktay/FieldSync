import 'package:bloc_test/bloc_test.dart';
import 'package:fieldsync/features/work_orders/domain/entities/work_order_enums.dart';
import 'package:fieldsync/features/work_orders/presentation/bloc/work_orders_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_dependencies.dart';

void main() {
  final now = DateTime(2026, 12, 1, 9);
  final orders = [
    sampleWorkOrder(id: 'today', scheduledStart: DateTime(2026, 12, 1, 14)),
    sampleWorkOrder(
      id: 'tomorrow',
      title: 'Generator service',
      customerName: 'Al Noor Clinic',
      scheduledStart: DateTime(2026, 12, 2, 10),
    ),
    sampleWorkOrder(
      id: 'closed',
      status: WorkOrderStatus.completed,
      scheduledStart: DateTime(2026, 12, 1, 8),
    ),
    sampleWorkOrder(id: 'unscheduled'),
  ];

  late FakeWorkOrderRepository repository;

  setUp(() => repository = FakeWorkOrderRepository()..orders.add(orders));

  WorkOrdersBloc build() => WorkOrdersBloc(repository, FixedClock(now));

  List<String> ids(WorkOrdersState s) => s.visible.map((w) => w.id).toList();

  blocTest<WorkOrdersBloc, WorkOrdersState>(
    'today shows everything scheduled for the current day',
    build: build,
    act: (b) => b.add(const WorkOrdersStarted()),
    verify: (b) => expect(ids(b.state), ['today', 'closed']),
  );

  blocTest<WorkOrdersBloc, WorkOrdersState>(
    'open hides completed and cancelled work',
    build: build,
    act: (b) => b
      ..add(const WorkOrdersStarted())
      ..add(const WorkOrdersFilterChanged(WorkOrderFilter.open)),
    verify: (b) => expect(ids(b.state), ['today', 'tomorrow', 'unscheduled']),
  );

  blocTest<WorkOrdersBloc, WorkOrdersState>(
    'done shows only closed work',
    build: build,
    act: (b) => b
      ..add(const WorkOrdersStarted())
      ..add(const WorkOrdersFilterChanged(WorkOrderFilter.done)),
    verify: (b) => expect(ids(b.state), ['closed']),
  );

  blocTest<WorkOrdersBloc, WorkOrdersState>(
    'search matches title and customer, case-insensitively',
    build: build,
    act: (b) => b
      ..add(const WorkOrdersStarted())
      ..add(const WorkOrdersFilterChanged(WorkOrderFilter.open))
      ..add(const WorkOrdersQueryChanged('  al noor ')),
    verify: (b) => expect(ids(b.state), ['tomorrow']),
  );

  blocTest<WorkOrdersBloc, WorkOrdersState>(
    'reacts to new data from the repository',
    build: build,
    act: (b) async {
      b.add(const WorkOrdersStarted());
      await Future<void>.delayed(Duration.zero);
      repository.orders.add([
        ...orders,
        sampleWorkOrder(
          id: 'urgent',
          scheduledStart: DateTime(2026, 12, 1, 11),
        ),
      ]);
    },
    verify: (b) => expect(ids(b.state), ['today', 'closed', 'urgent']),
  );

  blocTest<WorkOrdersBloc, WorkOrdersState>(
    'surfaces repository errors',
    build: build,
    act: (b) async {
      b.add(const WorkOrdersStarted());
      await Future<void>.delayed(Duration.zero);
      repository.orders.addError(Exception('disk'));
    },
    verify: (b) => expect(b.state.status, WorkOrdersStatus.failure),
  );
}
