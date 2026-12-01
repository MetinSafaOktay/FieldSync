import 'package:fieldsync/core/error/failures.dart';
import 'package:fieldsync/core/sync/remote_change_source.dart';

/// In-memory stand-in for the Supabase tables, already filtered by what
/// row level security would let the user see.
class FakeRemoteChangeSource implements RemoteChangeSource {
  final Map<String, List<JsonRow>> tables = {};
  final List<String> calls = [];

  void put(String table, JsonRow row) {
    final rows = tables.putIfAbsent(table, () => []);
    rows
      ..removeWhere((r) => r['id'] == row['id'])
      ..add(row);
  }

  void remove(String table, String id) =>
      tables[table]?.removeWhere((r) => r['id'] == id);

  JsonRow? row(String table, String id) =>
      tables[table]?.where((r) => r['id'] == id).firstOrNull;

  /// Every batch received by [push].
  final List<List<JsonRow>> pushed = [];

  /// Makes the next [push] fail as if the device were offline.
  bool offline = false;

  /// Columns the fake server refuses, mimicking the write guards.
  Set<String> forbiddenColumns = {};

  int _clock = 100;

  /// Simplified `push_changes`: version check, apply, bump version.
  @override
  Future<List<JsonRow>> push(List<JsonRow> changes) async {
    if (offline) throw const NetworkFailure('offline');
    pushed.add(changes);
    return [for (final c in changes) _apply(c)];
  }

  JsonRow _apply(JsonRow c) {
    final table = c['table'] as String;
    final id = c['row_id'] as String;
    final fields = (c['fields'] as Map).cast<String, Object?>();
    final result = <String, Object?>{'change_id': c['change_id']};
    final bad = fields.keys.where(forbiddenColumns.contains);
    if (bad.isNotEmpty) {
      return result
        ..['status'] = 'rejected'
        ..['error'] = 'column ${bad.first} is not writable';
    }
    final updatedAt = ts(30, _clock++ % 60);
    if (c['op'] == 'insert') {
      final created = <String, Object?>{
        'id': id,
        ...fields,
        // Like sync_insert: the caller becomes author / creator.
        if (table == 'work_order_notes') 'author_id': 'tech-1',
        if (table == 'attachments') 'created_by': 'tech-1',
        'version': 1,
        'created_at': updatedAt,
        'updated_at': updatedAt,
        'deleted_at': null,
      };
      put(table, created);
      return result
        ..['status'] = 'applied'
        ..['row'] = created;
    }
    final current = row(table, id);
    if (current == null) {
      return result
        ..['status'] = 'rejected'
        ..['error'] = 'not_found';
    }
    if (current['version'] != c['base_version']) {
      return result
        ..['status'] = 'conflict'
        ..['row'] = current;
    }
    final updated = {
      ...current,
      ...fields,
      'version': (current['version']! as int) + 1,
      'updated_at': updatedAt,
    };
    put(table, updated);
    return result
      ..['status'] = 'applied'
      ..['row'] = updated;
  }

  @override
  Future<List<JsonRow>> fetchChanges(
    String table, {
    required DateTime? since,
    required int offset,
    required int limit,
  }) async {
    calls.add('changes:$table');
    final rows = [...?tables[table]]
      ..removeWhere(
        (r) =>
            since != null &&
            DateTime.parse(r['updated_at'] as String).isBefore(since),
      )
      ..sort((a, b) {
        final byTime = (a['updated_at'] as String).compareTo(
          b['updated_at'] as String,
        );
        return byTime != 0
            ? byTime
            : (a['id'] as String).compareTo(b['id'] as String);
      });
    return rows.skip(offset).take(limit).toList();
  }

  @override
  Future<List<JsonRow>> fetchWhereIn(
    String table,
    String column,
    Iterable<String> values,
  ) async {
    calls.add('wherein:$table');
    final wanted = values.toSet();
    return [...?tables[table]]..retainWhere((r) => wanted.contains(r[column]));
  }

  @override
  Future<Set<String>> fetchIds(String table) async => {
    for (final r in tables[table] ?? const <JsonRow>[]) r['id'] as String,
  };
}

// ---------------------------------------------------------------------------
// Row builders matching the server JSON shape
// ---------------------------------------------------------------------------

String ts(int minute, [int second = 0]) =>
    DateTime.utc(2026, 12, 1, 8, minute, second, 0, 123).toIso8601String();

JsonRow customerJson(String id, {int version = 1, String? updatedAt}) => {
  'id': id,
  'version': version,
  'updated_at': updatedAt ?? ts(0),
  'deleted_at': null,
  'name': 'Customer $id',
  'phone': null,
  'email': null,
  'address': 'Street 1',
  'latitude': 41,
  'longitude': 29.5,
};

JsonRow workOrderJson(
  String id, {
  required String customerId,
  int version = 1,
  String? updatedAt,
  String status = 'assigned',
  String? deletedAt,
  String? scheduledStart,
  String title = 'Job',
}) => {
  'id': id,
  'version': version,
  'updated_at': updatedAt ?? ts(0),
  'deleted_at': deletedAt,
  'number': 'WO-$id',
  'customer_id': customerId,
  'assigned_to': 'tech-1',
  'title': title,
  'description': '',
  'priority': 'normal',
  'status': status,
  'scheduled_start': scheduledStart,
  'scheduled_end': null,
  'started_at': null,
  'completed_at': null,
  'created_at': ts(0),
};

JsonRow checklistJson(
  String id, {
  required String workOrderId,
  int version = 1,
  String? updatedAt,
  bool isDone = false,
  int position = 0,
}) => {
  'id': id,
  'version': version,
  'updated_at': updatedAt ?? ts(0),
  'deleted_at': null,
  'work_order_id': workOrderId,
  'label': 'Item $id',
  'position': position,
  'is_done': isDone,
  'done_at': null,
};
