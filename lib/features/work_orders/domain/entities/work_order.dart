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
  }) = _WorkOrder;
}

@freezed
abstract class ChecklistItem with _$ChecklistItem {
  const factory ChecklistItem({
    required String id,
    required String label,
    required bool isDone,
    required int position,
  }) = _ChecklistItem;
}

/// A work order with everything the detail screen needs.
@freezed
abstract class WorkOrderDetail with _$WorkOrderDetail {
  const factory WorkOrderDetail({
    required WorkOrder workOrder,
    required List<ChecklistItem> checklist,
  }) = _WorkOrderDetail;
}
