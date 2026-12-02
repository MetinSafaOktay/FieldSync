import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../features/work_orders/domain/entities/work_order_enums.dart';

part 'dispatch_entities.freezed.dart';

@freezed
abstract class Technician with _$Technician {
  const factory Technician({
    required String id,
    required String fullName,

    /// Deactivated technicians keep their name on past work orders but
    /// can't be assigned new ones.
    @Default(true) bool active,
  }) = _Technician;
}

/// A technician's account as managed by the office.
@freezed
abstract class TechnicianAccount with _$TechnicianAccount {
  const factory TechnicianAccount({
    required String id,
    required String fullName,
    required String email,
    required bool active,
    required int version,
    @Default(0) int openWorkOrders,
    String? phone,
  }) = _TechnicianAccount;
}

/// A new technician account with its first password, which the office
/// hands over to the technician.
@freezed
abstract class NewTechnician with _$NewTechnician {
  const factory NewTechnician({
    required String fullName,
    required String email,
    required String password,
    String? phone,
  }) = _NewTechnician;
}

@freezed
abstract class Customer with _$Customer {
  const factory Customer({
    required String id,
    required String name,
    required String address,
    String? phone,
    String? email,

    /// Server version the row was loaded at; sent back with edits.
    @Default(1) int version,
  }) = _Customer;
}

/// Values for creating or editing a customer.
@freezed
abstract class CustomerDraft with _$CustomerDraft {
  const factory CustomerDraft({
    required String name,
    required String address,
    String? phone,
    String? email,
  }) = _CustomerDraft;

  factory CustomerDraft.fromCustomer(Customer c) => CustomerDraft(
    name: c.name,
    address: c.address,
    phone: c.phone,
    email: c.email,
  );
}

/// A work order as the office sees it: every assignee, live.
@freezed
abstract class BoardWorkOrder with _$BoardWorkOrder {
  const factory BoardWorkOrder({
    required String id,
    required String number,
    required String title,
    required String description,
    required WorkOrderStatus status,
    required WorkOrderPriority priority,
    required String customerId,
    required String customerName,
    required String customerAddress,
    required DateTime updatedAt,

    /// Server version the row was loaded at; sent back with edits.
    required int version,
    String? assigneeId,
    DateTime? scheduledStart,
    DateTime? scheduledEnd,
    DateTime? startedAt,
    DateTime? completedAt,
    @Default(0) int checklistDone,
    @Default(0) int checklistTotal,
  }) = _BoardWorkOrder;

  const BoardWorkOrder._();

  bool get isUnassigned => assigneeId == null;
}

/// Values for creating a work order or editing its office-owned fields.
@freezed
abstract class WorkOrderDraft with _$WorkOrderDraft {
  const factory WorkOrderDraft({
    required String customerId,
    required String title,
    @Default('') String description,
    @Default(WorkOrderPriority.normal) WorkOrderPriority priority,
    String? assigneeId,
    DateTime? scheduledStart,
    DateTime? scheduledEnd,

    /// Only used when creating.
    @Default(<String>[]) List<String> checklist,
  }) = _WorkOrderDraft;

  factory WorkOrderDraft.fromWorkOrder(BoardWorkOrder w) => WorkOrderDraft(
    customerId: w.customerId,
    title: w.title,
    description: w.description,
    priority: w.priority,
    assigneeId: w.assigneeId,
    scheduledStart: w.scheduledStart,
    scheduledEnd: w.scheduledEnd,
  );
}

@freezed
abstract class DetailChecklistItem with _$DetailChecklistItem {
  const factory DetailChecklistItem({
    required String id,
    required String label,
    required bool isDone,
    required int position,
    DateTime? doneAt,
  }) = _DetailChecklistItem;
}

@freezed
abstract class DetailNote with _$DetailNote {
  const factory DetailNote({
    required String id,
    required String body,
    required String authorName,
    required DateTime createdAt,
  }) = _DetailNote;
}

@freezed
abstract class DetailAttachment with _$DetailAttachment {
  const factory DetailAttachment({
    required String id,
    required AttachmentKind kind,
    required DateTime capturedAt,

    /// Short-lived signed URL; null if the file could not be signed.
    String? url,
  }) = _DetailAttachment;
}

/// Child rows of one work order, shown in the detail panel.
@freezed
abstract class WorkOrderDetails with _$WorkOrderDetails {
  const factory WorkOrderDetails({
    @Default(<DetailChecklistItem>[]) List<DetailChecklistItem> checklist,
    @Default(<DetailNote>[]) List<DetailNote> notes,
    @Default(<DetailAttachment>[]) List<DetailAttachment> attachments,
  }) = _WorkOrderDetails;
}
