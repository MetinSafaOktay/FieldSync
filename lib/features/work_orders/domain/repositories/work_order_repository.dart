import '../entities/work_order.dart';

/// Reads work orders from the local database. Never touches the network:
/// the sync engine keeps the local copy up to date.
abstract interface class WorkOrderRepository {
  /// Non-deleted work orders, ordered by scheduled start.
  Stream<List<WorkOrder>> watchAll();

  /// Emits `null` if the work order does not exist (anymore) locally.
  Stream<WorkOrderDetail?> watchDetail(String id);
}
