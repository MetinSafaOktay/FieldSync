import 'dart:async';

import 'package:rxdart/rxdart.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/error/failures.dart';
import '../../core/error/network_errors.dart';
import '../../features/work_orders/domain/entities/work_order_enums.dart';
import '../domain/entities/dispatch_entities.dart';
import '../domain/repositories/dispatch_repository.dart';

class SupabaseDispatchRepository implements DispatchRepository {
  SupabaseDispatchRepository(this._client);

  final SupabaseClient _client;
  final _live = BehaviorSubject<bool>.seeded(false);

  /// The board subscription currently reporting liveness. A board that is
  /// being torn down (e.g. after signing out and in again) must not
  /// overwrite the state of its successor.
  Object? _liveOwner;

  /// Signed attachment URLs by storage path, reused until shortly before
  /// they expire so images don't reload on every change notification.
  final _signedUrls = <String, (String, DateTime)>{};
  static const _urlLifetime = Duration(hours: 1);

  static const _boardColumns =
      'id, number, title, description, status, priority, customer_id, '
      'assigned_to, scheduled_start, scheduled_end, started_at, completed_at, '
      'updated_at, version, customers(name, address), '
      'checklist_items(is_done, deleted_at)';

  // ------------------------------------------------------------------ reads

  @override
  Stream<List<BoardWorkOrder>> watchBoard() => _liveQuery(
    name: 'board',
    tables: const ['work_orders', 'checklist_items', 'customers'],
    reportsLiveness: true,
    load: _loadBoard,
  );

  Future<List<BoardWorkOrder>> _loadBoard() async {
    final rows = await _client
        .from('work_orders')
        .select(_boardColumns)
        .isFilter('deleted_at', null)
        .order('scheduled_start', ascending: true, nullsFirst: false)
        .order('number', ascending: true);
    return rows.map(_boardWorkOrder).toList();
  }

  static BoardWorkOrder _boardWorkOrder(Map<String, dynamic> r) {
    final customer = r['customers'] as Map<String, dynamic>?;
    final items = (r['checklist_items'] as List)
        .cast<Map<String, dynamic>>()
        .where((i) => i['deleted_at'] == null);
    return BoardWorkOrder(
      id: r['id'] as String,
      number: r['number'] as String,
      title: r['title'] as String,
      description: r['description'] as String,
      status: WorkOrderStatus.fromWire(r['status'] as String),
      priority: WorkOrderPriority.fromWire(r['priority'] as String),
      customerId: r['customer_id'] as String,
      customerName: customer?['name'] as String? ?? '',
      customerAddress: customer?['address'] as String? ?? '',
      assigneeId: r['assigned_to'] as String?,
      scheduledStart: _date(r['scheduled_start']),
      scheduledEnd: _date(r['scheduled_end']),
      startedAt: _date(r['started_at']),
      completedAt: _date(r['completed_at']),
      updatedAt: _date(r['updated_at'])!,
      version: r['version'] as int,
      checklistDone: items.where((i) => i['is_done'] == true).length,
      checklistTotal: items.length,
    );
  }

  @override
  Stream<WorkOrderDetails> watchDetails(String workOrderId) => _liveQuery(
    name: 'details',
    tables: const ['checklist_items', 'work_order_notes', 'attachments'],
    filter: PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'work_order_id',
      value: workOrderId,
    ),
    load: () => _loadDetails(workOrderId),
  );

  Future<WorkOrderDetails> _loadDetails(String workOrderId) async {
    final (checklist, notes, attachments) = await (
      _client
          .from('checklist_items')
          .select('id, label, is_done, position, done_at')
          .eq('work_order_id', workOrderId)
          .isFilter('deleted_at', null)
          .order('position', ascending: true),
      _client
          .from('work_order_notes')
          .select('id, body, created_at, profiles(full_name)')
          .eq('work_order_id', workOrderId)
          .isFilter('deleted_at', null)
          .order('created_at', ascending: true),
      _client
          .from('attachments')
          .select('id, kind, storage_path, captured_at')
          .eq('work_order_id', workOrderId)
          .isFilter('deleted_at', null)
          .order('captured_at', ascending: true),
    ).wait;

    final urls = await _sign([
      for (final a in attachments) a['storage_path'] as String,
    ]);

    return WorkOrderDetails(
      checklist: [
        for (final r in checklist)
          DetailChecklistItem(
            id: r['id'] as String,
            label: r['label'] as String,
            isDone: r['is_done'] as bool,
            position: r['position'] as int,
            doneAt: _date(r['done_at']),
          ),
      ],
      notes: [
        for (final r in notes)
          DetailNote(
            id: r['id'] as String,
            body: r['body'] as String,
            authorName:
                (r['profiles'] as Map<String, dynamic>?)?['full_name']
                    as String? ??
                '',
            createdAt: _date(r['created_at'])!,
          ),
      ],
      attachments: [
        for (final r in attachments)
          DetailAttachment(
            id: r['id'] as String,
            kind: AttachmentKind.fromWire(r['kind'] as String),
            capturedAt: _date(r['captured_at'])!,
            url: urls[r['storage_path']],
          ),
      ],
    );
  }

  Future<Map<String, String>> _sign(List<String> paths) async {
    final now = DateTime.now();
    final margin = now.add(const Duration(minutes: 5));
    final missing = [
      for (final p in paths)
        if (!(_signedUrls[p]?.$2.isAfter(margin) ?? false)) p,
    ];
    if (missing.isNotEmpty) {
      final results = await _client.storage
          .from('attachments')
          .createSignedUrlsResult(missing, _urlLifetime.inSeconds);
      for (final r in results) {
        if (r is SignedUrlSuccess) {
          _signedUrls[r.path] = (r.signedUrl, now.add(_urlLifetime));
        }
      }
    }
    return {
      for (final p in paths)
        if (_signedUrls[p] case (final url, _)) p: url,
    };
  }

  @override
  Stream<bool> watchLive() => _live.stream.distinct();

  @override
  Future<List<Technician>> technicians() => _guard(() async {
    final rows = await _client
        .from('profiles')
        .select('id, full_name, deleted_at')
        .eq('role', 'technician')
        .order('full_name', ascending: true);
    return [
      for (final r in rows)
        Technician(
          id: r['id'] as String,
          fullName: r['full_name'] as String,
          active: r['deleted_at'] == null,
        ),
    ];
  });

  @override
  Future<List<TechnicianAccount>> technicianAccounts() => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>('list_technicians');
    return [
      for (final r in rows.cast<Map<String, dynamic>>())
        TechnicianAccount(
          id: r['id'] as String,
          fullName: r['full_name'] as String,
          email: r['email'] as String,
          phone: r['phone'] as String?,
          active: r['active'] as bool,
          version: r['version'] as int,
          openWorkOrders: r['open_work_orders'] as int,
        ),
    ];
  });

  @override
  Future<void> createTechnician(NewTechnician technician) => _admin({
    'action': 'create',
    'full_name': technician.fullName.trim(),
    'email': technician.email.trim(),
    'phone': technician.phone?.trim(),
    'password': technician.password,
  });

  @override
  Future<void> updateTechnician(
    String id,
    int version, {
    required String fullName,
    String? phone,
  }) => _guard(() async {
    final rows = await _client
        .from('profiles')
        .update({
          'full_name': fullName.trim(),
          'phone': (phone == null || phone.trim().isEmpty)
              ? null
              : phone.trim(),
        })
        .eq('id', id)
        .eq('version', version)
        .select('id');
    if (rows.isEmpty) throw const StaleWriteFailure();
  });

  @override
  Future<void> setTechnicianActive(String id, {required bool active}) =>
      _admin({'action': 'set_active', 'user_id': id, 'active': active});

  @override
  Future<void> resetTechnicianPassword(String id, String password) =>
      _admin({'action': 'reset_password', 'user_id': id, 'password': password});

  /// Account changes that need the Auth admin API go through the
  /// `manage-technicians` edge function, which checks the caller's role.
  Future<void> _admin(Map<String, Object?> body) => _guard(() async {
    try {
      await _client.functions.invoke('manage-technicians', body: body);
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? details['error'] : null;
      throw switch (code) {
        'email_exists' => const ValidationFailure(ValidationCode.emailTaken),
        'weak_password' => const ValidationFailure(ValidationCode.weakPassword),
        'has_open_work_orders' => const ValidationFailure(
          ValidationCode.hasOpenWorkOrders,
        ),
        'forbidden' || 'not_signed_in' => AccessDeniedFailure('$code'),
        _ => UnknownFailure('${e.status} $code'),
      };
    }
  });

  static const _customerColumns = 'id, name, address, phone, email, version';

  static Customer _customer(Map<String, dynamic> r) => Customer(
    id: r['id'] as String,
    name: r['name'] as String,
    address: r['address'] as String,
    phone: r['phone'] as String?,
    email: r['email'] as String?,
    version: r['version'] as int,
  );

  static Map<String, Object?> _customerValues(CustomerDraft d) {
    String? blankToNull(String? v) =>
        v == null || v.trim().isEmpty ? null : v.trim();
    return {
      'name': d.name.trim(),
      'address': d.address.trim(),
      'phone': blankToNull(d.phone),
      'email': blankToNull(d.email),
    };
  }

  @override
  Future<List<Customer>> customers() => _guard(() async {
    final rows = await _client
        .from('customers')
        .select(_customerColumns)
        .isFilter('deleted_at', null)
        .order('name', ascending: true);
    return rows.map(_customer).toList();
  });

  @override
  Future<Customer> createCustomer(CustomerDraft draft) => _guard(() async {
    final row = await _client
        .from('customers')
        .insert({'id': const Uuid().v4(), ..._customerValues(draft)})
        .select(_customerColumns)
        .single();
    return _customer(row);
  });

  @override
  Future<Customer> updateCustomer(
    String id,
    int version,
    CustomerDraft draft,
  ) => _guard(() async {
    final row = await _client
        .from('customers')
        .update(_customerValues(draft))
        .eq('id', id)
        .eq('version', version)
        .select(_customerColumns)
        .maybeSingle();
    if (row == null) throw const StaleWriteFailure();
    return _customer(row);
  });

  // ----------------------------------------------------------------- writes

  @override
  Future<String> create(WorkOrderDraft draft) => _guard(() async {
    final row = await _client.rpc<Map<String, dynamic>>(
      'create_work_order',
      params: {
        'p_customer_id': draft.customerId,
        'p_title': draft.title,
        'p_description': draft.description,
        'p_priority': draft.priority.name,
        'p_assigned_to': draft.assigneeId,
        'p_scheduled_start': draft.scheduledStart?.toUtc().toIso8601String(),
        'p_scheduled_end': draft.scheduledEnd?.toUtc().toIso8601String(),
        'p_checklist': draft.checklist,
      },
    );
    return row['id'] as String;
  });

  @override
  Future<void> update(String id, int version, WorkOrderDraft draft) =>
      _updateIfCurrent(id, version, {
        'customer_id': draft.customerId,
        'title': draft.title.trim(),
        'description': draft.description,
        'priority': draft.priority.name,
        'assigned_to': draft.assigneeId,
        'scheduled_start': draft.scheduledStart?.toUtc().toIso8601String(),
        'scheduled_end': draft.scheduledEnd?.toUtc().toIso8601String(),
      });

  @override
  Future<void> setStatus(String id, int version, WorkOrderStatus status) =>
      _updateIfCurrent(id, version, {
        'status': status.wire,
        // Reopening starts the job over.
        if (status == WorkOrderStatus.assigned) ...{
          'started_at': null,
          'completed_at': null,
        },
      });

  /// Optimistic concurrency: the update only matches the row at [version].
  Future<void> _updateIfCurrent(
    String id,
    int version,
    Map<String, Object?> values,
  ) => _guard(() async {
    final rows = await _client
        .from('work_orders')
        .update(values)
        .eq('id', id)
        .eq('version', version)
        .select('id');
    if (rows.isEmpty) throw const StaleWriteFailure();
  });

  @override
  Future<void> addChecklistItem(String workOrderId, String label) =>
      _guard(() async {
        final last = await _client
            .from('checklist_items')
            .select('position')
            .eq('work_order_id', workOrderId)
            .order('position', ascending: false)
            .limit(1)
            .maybeSingle();
        await _client.from('checklist_items').insert({
          'id': const Uuid().v4(),
          'work_order_id': workOrderId,
          'label': label.trim(),
          'position': ((last?['position'] as int?) ?? -1) + 1,
        });
      });

  @override
  Future<void> removeChecklistItem(String itemId) => _guard(() async {
    await _client
        .from('checklist_items')
        .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', itemId);
  });

  // ---------------------------------------------------------------- helpers

  /// Loads [load] when listened to and again (debounced) after every change
  /// notification on [tables]. Reloading the whole query keeps the client
  /// simple and is plenty fast at an office's scale.
  Stream<T> _liveQuery<T>({
    required String name,
    required List<String> tables,
    required Future<T> Function() load,
    PostgresChangeFilter? filter,
    bool reportsLiveness = false,
  }) {
    late final StreamController<T> controller;
    RealtimeChannel? channel;
    Timer? debounce;
    var closed = false;
    final owner = Object();

    Future<void> reload() async {
      try {
        final value = await _guard(load);
        if (!closed) controller.add(value);
      } on Failure catch (f, s) {
        if (!closed) controller.addError(f, s);
      }
    }

    controller = StreamController<T>(
      onListen: () {
        unawaited(reload());
        var ch = _client.channel('$name:${const Uuid().v4()}');
        for (final table in tables) {
          ch = ch.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            filter: filter,
            callback: (_) {
              debounce?.cancel();
              debounce = Timer(const Duration(milliseconds: 250), reload);
            },
          );
        }
        channel = ch.subscribe((status, _) {
          final up = status == RealtimeSubscribeStatus.subscribed;
          if (closed) return;
          if (reportsLiveness) {
            _liveOwner = owner;
            _live.add(up);
          }
          // Catch up on anything that changed while (re)connecting.
          if (up) unawaited(reload());
        });
      },
      onCancel: () {
        closed = true;
        debounce?.cancel();
        if (reportsLiveness && identical(_liveOwner, owner)) {
          _liveOwner = null;
          _live.add(false);
        }
        // Leaving a channel waits for the server's reply (or a timeout);
        // don't hold up the cancel, a new session may be starting already.
        if (channel != null) unawaited(_client.removeChannel(channel!));
        unawaited(controller.close());
      },
    );
    return controller.stream;
  }

  static DateTime? _date(Object? value) =>
      value == null ? null : DateTime.parse(value as String);

  /// Translates SDK errors into `Failure`s.
  static Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on Failure {
      rethrow;
    } on PostgrestException catch (e) {
      throw switch (e.code) {
        '42501' => AccessDeniedFailure(e.message),
        _ => UnknownFailure(e.message),
      };
    } catch (e) {
      if (isNetworkError(e)) throw NetworkFailure(e.toString());
      throw UnknownFailure(e.toString());
    }
  }
}
