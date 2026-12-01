typedef JsonRow = Map<String, dynamic>;

/// Read access to the server tables, as seen through row level security.
abstract interface class RemoteChangeSource {
  /// Rows with `updated_at >= since` (all rows when [since] is null),
  /// ordered by `updated_at, id`.
  Future<List<JsonRow>> fetchChanges(
    String table, {
    required DateTime? since,
    required int offset,
    required int limit,
  });

  /// Rows whose [column] is one of [values], regardless of `updated_at`.
  Future<List<JsonRow>> fetchWhereIn(
    String table,
    String column,
    Iterable<String> values,
  );

  /// Ids of every row of [table] the current user may still see.
  Future<Set<String>> fetchIds(String table);

  /// Sends outbox entries to the `push_changes` RPC; one result per change,
  /// in order (see `supabase/migrations/*_push_changes.sql`).
  Future<List<JsonRow>> push(List<JsonRow> changes);
}
