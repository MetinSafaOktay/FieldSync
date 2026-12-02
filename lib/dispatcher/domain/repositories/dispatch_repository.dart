import '../../../features/work_orders/domain/entities/work_order_enums.dart';
import '../entities/dispatch_entities.dart';

/// Office-side access to work orders. Unlike the technician app there is no
/// local database: the panel is always online and reads the server directly,
/// refreshed by realtime change notifications.
///
/// Methods throw a `Failure` (see core/error/failures.dart).
abstract interface class DispatchRepository {
  /// All work orders that are not deleted. Emits again whenever a work order
  /// or checklist item changes on the server, from any client.
  Stream<List<BoardWorkOrder>> watchBoard();

  /// Checklist, notes and attachments of one work order, live.
  Stream<WorkOrderDetails> watchDetails(String workOrderId);

  /// Emits true while the realtime connection is up.
  Stream<bool> watchLive();

  /// Every technician, active or not (see [Technician.active]).
  Future<List<Technician>> technicians();

  Future<List<TechnicianAccount>> technicianAccounts();

  /// Throws `ValidationFailure` with `emailTaken` or `weakPassword`.
  Future<void> createTechnician(NewTechnician technician);

  /// Name and phone. Throws `StaleWriteFailure` if the profile changed
  /// since [version] was loaded.
  Future<void> updateTechnician(
    String id,
    int version, {
    required String fullName,
    String? phone,
  });

  /// Deactivating blocks sign-in and assignment; throws `ValidationFailure`
  /// with `hasOpenWorkOrders` while work is still assigned.
  Future<void> setTechnicianActive(String id, {required bool active});

  Future<void> resetTechnicianPassword(String id, String password);

  Future<List<Customer>> customers();

  Future<Customer> createCustomer(CustomerDraft draft);

  /// Throws `StaleWriteFailure` if the customer changed since [version]
  /// was loaded.
  Future<Customer> updateCustomer(String id, int version, CustomerDraft draft);

  /// Returns the new work order's id.
  Future<String> create(WorkOrderDraft draft);

  /// Writes the office-owned fields. Throws `StaleWriteFailure` if the work
  /// order changed since [version] was loaded.
  Future<void> update(String id, int version, WorkOrderDraft draft);

  /// Cancelling or reopening (back to assigned). Same concurrency rule as
  /// [update].
  Future<void> setStatus(String id, int version, WorkOrderStatus status);

  Future<void> addChecklistItem(String workOrderId, String label);

  /// Soft delete, so technicians' devices drop the item on their next pull.
  Future<void> removeChecklistItem(String itemId);
}
