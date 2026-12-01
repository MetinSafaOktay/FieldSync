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
