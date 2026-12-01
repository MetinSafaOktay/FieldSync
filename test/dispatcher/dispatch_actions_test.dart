import 'package:fieldsync/core/error/failures.dart';
import 'package:fieldsync/dispatcher/domain/entities/dispatch_entities.dart';
import 'package:fieldsync/dispatcher/presentation/details/details_cubit.dart';
import 'package:fieldsync/dispatcher/presentation/form/work_order_form_cubit.dart';
import 'package:fieldsync/features/work_orders/domain/entities/work_order_enums.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_dispatch_repository.dart';

void main() {
  late FakeDispatchRepository repository;

  setUp(() => repository = FakeDispatchRepository());
  tearDown(() => repository.close());

  group('WorkOrderFormCubit', () {
    const draft = WorkOrderDraft(
      customerId: 'c1',
      title: 'Dock door',
      checklist: ['Check wiring'],
    );

    test('loads customers and technicians', () async {
      final cubit = WorkOrderFormCubit(repository);
      await cubit.load();
      expect(cubit.state.status, FormStatus.ready);
      expect(cubit.state.customers, hasLength(1));
      expect(cubit.state.technicians, hasLength(2));
      await cubit.close();
    });

    test('creates a new work order', () async {
      final cubit = WorkOrderFormCubit(repository);
      await cubit.load();
      await cubit.submit(draft);
      expect(cubit.state.status, FormStatus.saved);
      expect(repository.created, [draft]);
      await cubit.close();
    });

    test('edits against the version it was opened at', () async {
      final cubit = WorkOrderFormCubit(
        repository,
        editing: boardWorkOrder(id: 'w1', version: 7),
      );
      await cubit.load();
      await cubit.submit(draft);
      expect(repository.updated.single.$1, 'w1');
      expect(repository.updated.single.$2, 7);
      await cubit.close();
    });

    test('reports a stale write and stays open', () async {
      final cubit = WorkOrderFormCubit(
        repository,
        editing: boardWorkOrder(id: 'w1'),
      );
      await cubit.load();
      repository.nextWriteFailure = const StaleWriteFailure();
      await cubit.submit(draft);
      expect(cubit.state.status, FormStatus.ready);
      expect(cubit.state.failure, const StaleWriteFailure());
      await cubit.close();
    });
  });

  group('DetailsCubit', () {
    test('shows the live child rows', () async {
      final cubit = DetailsCubit(repository, 'w1');
      const details = WorkOrderDetails(
        checklist: [
          DetailChecklistItem(id: 'i1', label: 'A', isDone: true, position: 0),
        ],
      );
      repository.details.add(details);
      await pumpEventQueue();
      expect(cubit.state.details, details);
      await cubit.close();
    });

    test('cancels and reopens with the loaded version', () async {
      final cubit = DetailsCubit(repository, 'w1');
      expect(await cubit.cancelWorkOrder(3), isTrue);
      expect(await cubit.reopen(4), isTrue);
      expect(repository.statusChanges, [
        ('w1', 3, WorkOrderStatus.cancelled),
        ('w1', 4, WorkOrderStatus.assigned),
      ]);
      await cubit.close();
    });

    test('ignores blank checklist items', () async {
      final cubit = DetailsCubit(repository, 'w1');
      expect(await cubit.addChecklistItem('  '), isFalse);
      expect(await cubit.addChecklistItem('Call customer'), isTrue);
      expect(repository.addedItems, [('w1', 'Call customer')]);
      await cubit.close();
    });

    test('exposes a failed action', () async {
      final cubit = DetailsCubit(repository, 'w1');
      repository.nextWriteFailure = const StaleWriteFailure();
      expect(await cubit.cancelWorkOrder(1), isFalse);
      expect(cubit.state.actionFailure, const StaleWriteFailure());
      expect(cubit.state.busy, isFalse);
      await cubit.close();
    });
  });
}
