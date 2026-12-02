import 'dart:async';

import 'package:fieldsync/core/error/failures.dart';
import 'package:fieldsync/dispatcher/domain/entities/dispatch_entities.dart';
import 'package:fieldsync/dispatcher/domain/repositories/dispatch_repository.dart';
import 'package:fieldsync/features/work_orders/domain/entities/work_order_enums.dart';

/// In-memory stand-in for the server: tests push board snapshots and
/// inspect the writes the office made.
class FakeDispatchRepository implements DispatchRepository {
  final board = StreamController<List<BoardWorkOrder>>.broadcast();
  final live = StreamController<bool>.broadcast();
  final details = StreamController<WorkOrderDetails>.broadcast();

  Future<void> close() async {
    await board.close();
    await live.close();
    await details.close();
  }

  List<Technician> techniciansList = const [
    Technician(id: 't1', fullName: 'Ayşe Yılmaz'),
    Technician(id: 't2', fullName: 'Omar Haddad'),
  ];
  List<Customer> customersList = const [
    Customer(id: 'c1', name: 'Kuzey Market', address: 'Kadıköy'),
  ];

  /// Thrown by the next write instead of applying it.
  Failure? nextWriteFailure;

  final created = <WorkOrderDraft>[];
  final updated = <(String id, int version, WorkOrderDraft draft)>[];
  final statusChanges = <(String id, int version, WorkOrderStatus status)>[];
  final addedItems = <(String workOrderId, String label)>[];
  final removedItems = <String>[];

  Future<void> _write(void Function() apply) async {
    final failure = nextWriteFailure;
    nextWriteFailure = null;
    if (failure != null) throw failure;
    apply();
  }

  @override
  Stream<List<BoardWorkOrder>> watchBoard() => board.stream;

  @override
  Stream<WorkOrderDetails> watchDetails(String workOrderId) => details.stream;

  @override
  Stream<bool> watchLive() => live.stream;

  @override
  Future<List<Technician>> technicians() async => techniciansList;

  @override
  Future<List<Customer>> customers() async => customersList;

  List<TechnicianAccount> accounts = const [
    TechnicianAccount(
      id: 't1',
      fullName: 'Ayşe Yılmaz',
      email: 'tech.ayse@fieldsync.test',
      active: true,
      version: 1,
      openWorkOrders: 3,
    ),
    TechnicianAccount(
      id: 't2',
      fullName: 'Omar Haddad',
      email: 'tech.omar@fieldsync.test',
      active: true,
      version: 1,
    ),
  ];
  final createdTechnicians = <NewTechnician>[];
  final activeChanges = <(String id, bool active)>[];
  final passwordResets = <(String id, String password)>[];

  @override
  Future<List<TechnicianAccount>> technicianAccounts() async => accounts;

  @override
  Future<void> createTechnician(NewTechnician technician) =>
      _write(() => createdTechnicians.add(technician));

  @override
  Future<void> updateTechnician(
    String id,
    int version, {
    required String fullName,
    String? phone,
  }) => _write(() {
    accounts = [
      for (final a in accounts)
        a.id == id
            ? a.copyWith(fullName: fullName, phone: phone, version: version + 1)
            : a,
    ];
  });

  @override
  Future<void> setTechnicianActive(String id, {required bool active}) =>
      _write(() {
        activeChanges.add((id, active));
        accounts = [
          for (final a in accounts) a.id == id ? a.copyWith(active: active) : a,
        ];
      });

  @override
  Future<void> resetTechnicianPassword(String id, String password) =>
      _write(() => passwordResets.add((id, password)));

  final createdCustomers = <CustomerDraft>[];
  final updatedCustomers = <(String id, int version, CustomerDraft draft)>[];

  @override
  Future<Customer> createCustomer(CustomerDraft draft) async {
    await _write(() => createdCustomers.add(draft));
    return Customer(
      id: 'new-customer',
      name: draft.name,
      address: draft.address,
    );
  }

  @override
  Future<Customer> updateCustomer(
    String id,
    int version,
    CustomerDraft draft,
  ) async {
    await _write(() => updatedCustomers.add((id, version, draft)));
    return Customer(
      id: id,
      name: draft.name,
      address: draft.address,
      version: version + 1,
    );
  }

  @override
  Future<String> create(WorkOrderDraft draft) async {
    await _write(() => created.add(draft));
    return 'new-id';
  }

  @override
  Future<void> update(String id, int version, WorkOrderDraft draft) =>
      _write(() => updated.add((id, version, draft)));

  @override
  Future<void> setStatus(String id, int version, WorkOrderStatus status) =>
      _write(() => statusChanges.add((id, version, status)));

  @override
  Future<void> addChecklistItem(String workOrderId, String label) =>
      _write(() => addedItems.add((workOrderId, label)));

  @override
  Future<void> removeChecklistItem(String itemId) =>
      _write(() => removedItems.add(itemId));
}

BoardWorkOrder boardWorkOrder({
  required String id,
  String? number,
  String title = 'Fix cooler',
  String customerName = 'Kuzey Market',
  WorkOrderStatus status = WorkOrderStatus.assigned,
  String? assigneeId = 't1',
  int version = 1,
}) => BoardWorkOrder(
  id: id,
  number: number ?? 'WO-$id',
  title: title,
  description: '',
  status: status,
  priority: WorkOrderPriority.normal,
  customerId: 'c1',
  customerName: customerName,
  customerAddress: 'Kadıköy',
  updatedAt: DateTime.utc(2026, 12, 2, 9),
  version: version,
  assigneeId: assigneeId,
);
