import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';
import 'package:rxdart/rxdart.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/error/failures.dart';
import '../../../core/files/local_file_store.dart';
import '../../../core/sync/outbox_writer.dart';
import '../../../core/utils/clock.dart';
import '../../auth/domain/repositories/auth_repository.dart';
import '../domain/entities/work_order.dart';
import '../domain/entities/work_order_enums.dart';
import '../domain/repositories/work_order_repository.dart';

@LazySingleton(as: WorkOrderRepository)
class DriftWorkOrderRepository implements WorkOrderRepository {
  DriftWorkOrderRepository(
    this._db,
    this._outbox,
    this._auth,
    this._clock,
    this._files, [
    @ignoreParam Uuid? uuid,
  ]) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final OutboxWriter _outbox;
  final AuthRepository _auth;
  final Clock _clock;
  final LocalFileStore _files;
  final Uuid _uuid;

  // ---------------------------------------------------------------- reads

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

  WorkOrder _map(TypedResult r, {bool pending = false, bool issue = false}) {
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
      hasPendingChanges: pending,
      hasSyncIssue: issue,
    );
  }

  /// Outbox entries: pending ones are on their way, the others (conflict,
  /// rejected) wait for the technician.
  Stream<List<OutboxEntry>> _watchOutbox({String? workOrderId}) {
    final q = _db.select(_db.outbox);
    if (workOrderId != null) {
      q.where((o) => o.workOrderId.equals(workOrderId));
    }
    return q.watch();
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
    return Rx.combineLatest2(query.watch(), _watchOutbox(), (
      List<TypedResult> rows,
      List<OutboxEntry> outbox,
    ) {
      final dirty = {
        for (final e in outbox)
          if (e.status == OutboxStatus.pending) e.workOrderId,
      };
      final issues = {
        for (final e in outbox)
          if (e.status != OutboxStatus.pending) e.workOrderId,
      };
      return [
        for (final r in rows)
          _map(
            r,
            pending: dirty.contains(r.readTable(wo).id),
            issue: issues.contains(r.readTable(wo).id),
          ),
      ];
    });
  }

  @override
  Stream<WorkOrderDetail?> watchDetail(String id) {
    final header = (_baseQuery()..where(_db.workOrders.id.equals(id)))
        .watchSingleOrNull();

    final checklist =
        (_db.select(_db.checklistItems)
              ..where((t) => t.workOrderId.equals(id) & t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.position)]))
            .watch();

    final notes =
        (_db.select(_db.workOrderNotes)
              ..where((t) => t.workOrderId.equals(id) & t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .watch();

    final attachments =
        (_db.select(_db.attachments)
              ..where((t) => t.workOrderId.equals(id) & t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.capturedAt)]))
            .watch();

    final me = _auth.currentUser?.id;

    return Rx.combineLatest5(
      header,
      checklist,
      notes,
      attachments,
      _watchOutbox(workOrderId: id),
      (
        TypedResult? h,
        List<ChecklistItemRow> items,
        List<WorkOrderNoteRow> noteRows,
        List<AttachmentRow> files,
        List<OutboxEntry> outbox,
      ) {
        if (h == null) return null;
        final pending = outbox.where((e) => e.status == OutboxStatus.pending);
        final dirtyRows = {for (final p in pending) p.rowId};
        return WorkOrderDetail(
          workOrder: _map(
            h,
            pending: pending.isNotEmpty,
            issue: outbox.any((e) => e.status != OutboxStatus.pending),
          ),
          checklist: [
            for (final r in items)
              ChecklistItem(
                id: r.id,
                label: r.label,
                isDone: r.isDone,
                position: r.position,
                isPending: dirtyRows.contains(r.id),
              ),
          ],
          notes: [
            for (final n in noteRows)
              WorkOrderNote(
                id: n.id,
                body: n.body,
                createdAt: n.createdAt,
                isMine: n.authorId == me,
                isPending: dirtyRows.contains(n.id),
              ),
          ],
          attachments: [
            for (final a in files)
              WorkOrderAttachment(
                id: a.id,
                kind: AttachmentKind.fromWire(a.kind),
                storagePath: a.storagePath,
                capturedAt: a.capturedAt,
                localPath: a.localPath,
                isPending: !a.uploaded || dirtyRows.contains(a.id),
              ),
          ],
        );
      },
    );
  }

  // --------------------------------------------------------------- writes

  DateTime _now() => _clock.now().toUtc();

  @override
  Future<void> advanceStatus(String workOrderId) => _db.transaction(() async {
    final row = await (_db.select(
      _db.workOrders,
    )..where((t) => t.id.equals(workOrderId))).getSingle();
    final current = WorkOrderStatus.fromWire(row.status);
    final next = current.next;
    if (next == null) {
      throw const ValidationFailure(ValidationCode.invalidTransition);
    }

    if (next == WorkOrderStatus.completed) {
      final open =
          await (_db.select(_db.checklistItems)..where(
                (t) =>
                    t.workOrderId.equals(workOrderId) &
                    t.deletedAt.isNull() &
                    t.isDone.equals(false),
              ))
              .get();
      if (open.isNotEmpty) {
        throw const ValidationFailure(ValidationCode.checklistIncomplete);
      }
      // Same rule as the server's guard_work_order_write.
      final signature =
          await (_db.select(_db.attachments)
                ..where(
                  (t) =>
                      t.workOrderId.equals(workOrderId) &
                      t.deletedAt.isNull() &
                      t.kind.equals(AttachmentKind.signature.name),
                )
                ..limit(1))
              .getSingleOrNull();
      if (signature == null) {
        throw const ValidationFailure(ValidationCode.signatureRequired);
      }
    }

    final now = _now();
    final fields = <String, Object?>{'status': next.wire};
    var companion = WorkOrdersCompanion(status: Value(next.wire));
    if (next == WorkOrderStatus.inProgress) {
      fields['started_at'] = now.toIso8601String();
      companion = companion.copyWith(startedAt: Value(now));
    } else if (next == WorkOrderStatus.completed) {
      fields['completed_at'] = now.toIso8601String();
      companion = companion.copyWith(completedAt: Value(now));
    }

    await (_db.update(
      _db.workOrders,
    )..where((t) => t.id.equals(workOrderId))).write(companion);
    await _outbox.record(
      table: 'work_orders',
      rowId: workOrderId,
      op: OutboxOp.update,
      fields: fields,
      baseVersion: row.version,
      baseFields: {
        'status': row.status,
        if (fields.containsKey('started_at'))
          'started_at': row.startedAt?.toIso8601String(),
        if (fields.containsKey('completed_at'))
          'completed_at': row.completedAt?.toIso8601String(),
      },
      workOrderId: workOrderId,
    );
  });

  @override
  Future<void> setChecklistItemDone(String itemId, {required bool done}) =>
      _db.transaction(() async {
        final item = await (_db.select(
          _db.checklistItems,
        )..where((t) => t.id.equals(itemId))).getSingle();
        final wo = await (_db.select(
          _db.workOrders,
        )..where((t) => t.id.equals(item.workOrderId))).getSingle();
        if (WorkOrderStatus.fromWire(wo.status).isClosed) {
          throw const ValidationFailure(ValidationCode.workOrderClosed);
        }
        if (item.isDone == done) return;

        final doneAt = done ? _now() : null;
        await (_db.update(
          _db.checklistItems,
        )..where((t) => t.id.equals(itemId))).write(
          ChecklistItemsCompanion(isDone: Value(done), doneAt: Value(doneAt)),
        );
        await _outbox.record(
          table: 'checklist_items',
          rowId: itemId,
          op: OutboxOp.update,
          fields: {'is_done': done, 'done_at': doneAt?.toIso8601String()},
          baseVersion: item.version,
          baseFields: {
            'is_done': item.isDone,
            'done_at': item.doneAt?.toIso8601String(),
          },
          workOrderId: item.workOrderId,
        );
      });

  @override
  Future<void> addNote(String workOrderId, String body) {
    final text = body.trim();
    if (text.isEmpty) {
      return Future.error(const ValidationFailure(ValidationCode.emptyNote));
    }
    return _db.transaction(() async {
      final id = _uuid.v4();
      final now = _now();
      await _db
          .into(_db.workOrderNotes)
          .insert(
            WorkOrderNotesCompanion.insert(
              id: id,
              // Local placeholder; the server assigns the real version.
              version: 0,
              updatedAt: now,
              workOrderId: workOrderId,
              authorId: _auth.currentUser?.id ?? '',
              body: text,
              createdAt: now,
            ),
          );
      await _outbox.record(
        table: 'work_order_notes',
        rowId: id,
        op: OutboxOp.insert,
        fields: {'work_order_id': workOrderId, 'body': text},
        workOrderId: workOrderId,
      );
    });
  }

  @override
  Future<void> addAttachment(
    String workOrderId,
    AttachmentKind kind,
    Uint8List bytes,
  ) async {
    final wo = await (_db.select(
      _db.workOrders,
    )..where((t) => t.id.equals(workOrderId))).getSingle();
    if (WorkOrderStatus.fromWire(wo.status).isClosed) {
      throw const ValidationFailure(ValidationCode.workOrderClosed);
    }

    final id = _uuid.v4();
    final (ext, mime) = switch (kind) {
      AttachmentKind.photo => ('jpg', 'image/jpeg'),
      AttachmentKind.signature => ('png', 'image/png'),
    };
    final storagePath = '$workOrderId/$id.$ext';
    final localPath = 'attachments/$storagePath';
    final now = _now();

    // File first: a row must never point to a file that is not there.
    await _files.write(localPath, bytes);
    await _db.transaction(() async {
      await _db
          .into(_db.attachments)
          .insert(
            AttachmentsCompanion.insert(
              id: id,
              version: 0,
              updatedAt: now,
              workOrderId: workOrderId,
              kind: kind.name,
              storagePath: storagePath,
              mimeType: mime,
              sizeBytes: bytes.length,
              capturedAt: now,
              createdBy: _auth.currentUser?.id ?? '',
              localPath: Value(localPath),
              uploaded: const Value(false),
            ),
          );
      await _outbox.record(
        table: 'attachments',
        rowId: id,
        op: OutboxOp.insert,
        fields: {
          'work_order_id': workOrderId,
          'kind': kind.name,
          'storage_path': storagePath,
          'mime_type': mime,
          'size_bytes': bytes.length,
          'captured_at': now.toIso8601String(),
        },
        workOrderId: workOrderId,
      );
    });
  }
}
