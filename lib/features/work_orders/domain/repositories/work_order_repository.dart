import 'dart:typed_data';

import '../entities/work_order.dart';
import '../entities/work_order_enums.dart';

/// Work orders as stored on the device. Never touches the network: reads come
/// from the local database and writes go to it plus the sync outbox, so every
/// action works offline.
abstract interface class WorkOrderRepository {
  /// Non-deleted work orders, ordered by scheduled start.
  Stream<List<WorkOrder>> watchAll();

  /// Emits `null` if the work order does not exist (anymore) locally.
  Stream<WorkOrderDetail?> watchDetail(String id);

  /// Moves the work order to its next status (see `WorkOrderStatus.next`).
  /// Throws `ValidationFailure` when the step is not allowed, e.g. completing
  /// with unticked checklist items.
  Future<void> advanceStatus(String workOrderId);

  Future<void> setChecklistItemDone(String itemId, {required bool done});

  Future<void> addNote(String workOrderId, String body);

  /// Stores a photo (JPEG) or signature (PNG) on the device and queues it
  /// for upload. Completing a work order requires a signature.
  Future<void> addAttachment(
    String workOrderId,
    AttachmentKind kind,
    Uint8List bytes,
  );
}
