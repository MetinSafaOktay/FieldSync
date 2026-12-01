import 'package:freezed_annotation/freezed_annotation.dart';

import 'work_order_enums.dart';

part 'work_order.freezed.dart';

@freezed
abstract class CustomerInfo with _$CustomerInfo {
  const factory CustomerInfo({
    required String id,
    required String name,
    required String address,
    String? phone,
    String? email,
  }) = _CustomerInfo;
}

/// A work order as shown in lists.
@freezed
abstract class WorkOrder with _$WorkOrder {
  const factory WorkOrder({
    required String id,
    required String number,
    required String title,
    required String description,
    required WorkOrderStatus status,
    required WorkOrderPriority priority,
    required CustomerInfo customer,
    DateTime? scheduledStart,
    DateTime? scheduledEnd,
    @Default(0) int checklistDone,
    @Default(0) int checklistTotal,

    /// Local changes to this work order (or its checklist/notes) that have
    /// not reached the server yet.
    @Default(false) bool hasPendingChanges,

    /// A change to this work order was not accepted and needs a decision.
    @Default(false) bool hasSyncIssue,
  }) = _WorkOrder;

  const WorkOrder._();

  bool get isChecklistComplete => checklistDone == checklistTotal;
}

@freezed
abstract class ChecklistItem with _$ChecklistItem {
  const factory ChecklistItem({
    required String id,
    required String label,
    required bool isDone,
    required int position,
    @Default(false) bool isPending,
  }) = _ChecklistItem;
}

@freezed
abstract class WorkOrderNote with _$WorkOrderNote {
  const factory WorkOrderNote({
    required String id,
    required String body,
    required DateTime createdAt,
    required bool isMine,
    @Default(false) bool isPending,
  }) = _WorkOrderNote;
}

/// A work order with everything the detail screen needs.
@freezed
abstract class WorkOrderDetail with _$WorkOrderDetail {
  const factory WorkOrderDetail({
    required WorkOrder workOrder,
    required List<ChecklistItem> checklist,
    @Default([]) List<WorkOrderNote> notes,
  }) = _WorkOrderDetail;
}
