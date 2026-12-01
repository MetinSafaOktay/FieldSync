import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';
import 'package:rxdart/rxdart.dart';

import '../../../core/database/app_database.dart';
import '../domain/entities/work_order.dart';
import '../domain/entities/work_order_enums.dart';
import '../domain/repositories/work_order_repository.dart';

@LazySingleton(as: WorkOrderRepository)
class DriftWorkOrderRepository implements WorkOrderRepository {
  DriftWorkOrderRepository(this._db);

  final AppDatabase _db;

  late final _doneCount = _db.checklistItems.id.count(
    filter: _db.checklistItems.isDone.equals(true),
  );
  late final _totalCount = _db.checklistItems.id.count();

  JoinedSelectStatement<HasResultSet, dynamic> _baseQuery() {
    final wo = _db.workOrders;
    final c = _db.customers;
    final ci = _db.checklistItems;
    return _db.select(wo).join([
        innerJoin(c, c.id.equalsExp(wo.customerId)),
        leftOuterJoin(
          ci,
          ci.workOrderId.equalsExp(wo.id) & ci.deletedAt.isNull(),
        ),
      ])
      ..addColumns([_doneCount, _totalCount])
      ..where(wo.deletedAt.isNull())
      ..groupBy([wo.id]);
  }

  WorkOrder _map(TypedResult r) {
    final w = r.readTable(_db.workOrders);
    final c = r.readTable(_db.customers);
    return WorkOrder(
      id: w.id,
      number: w.number,
      title: w.title,
      description: w.description,
      status: WorkOrderStatus.fromWire(w.status),
      priority: WorkOrderPriority.fromWire(w.priority),
      scheduledStart: w.scheduledStart,
      scheduledEnd: w.scheduledEnd,
      customer: CustomerInfo(
        id: c.id,
        name: c.name,
        address: c.address,
        phone: c.phone,
        email: c.email,
      ),
      checklistDone: r.read(_doneCount) ?? 0,
      checklistTotal: r.read(_totalCount) ?? 0,
    );
  }

  @override
  Stream<List<WorkOrder>> watchAll() {
    final wo = _db.workOrders;
    final query = _baseQuery()
      ..orderBy([
        // Unscheduled work orders last.
        OrderingTerm(expression: wo.scheduledStart.isNull()),
        OrderingTerm.asc(wo.scheduledStart),
        OrderingTerm.asc(wo.number),
      ]);
    return query.watch().map((rows) => rows.map(_map).toList());
  }

  @override
  Stream<WorkOrderDetail?> watchDetail(String id) {
    final header = (_baseQuery()..where(_db.workOrders.id.equals(id)))
        .watchSingleOrNull()
        .map((r) => r == null ? null : _map(r));

    final checklist =
        (_db.select(_db.checklistItems)
              ..where((t) => t.workOrderId.equals(id) & t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.position)]))
            .watch()
            .map(
              (rows) => [
                for (final r in rows)
                  ChecklistItem(
                    id: r.id,
                    label: r.label,
                    isDone: r.isDone,
                    position: r.position,
                  ),
              ],
            );

    return Rx.combineLatest2(
      header,
      checklist,
      (WorkOrder? w, List<ChecklistItem> items) =>
          w == null ? null : WorkOrderDetail(workOrder: w, checklist: items),
    );
  }
}
