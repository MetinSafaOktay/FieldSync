import 'package:injectable/injectable.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../error/failures.dart';
import '../error/network_errors.dart';
import 'remote_change_source.dart';

@LazySingleton(as: RemoteChangeSource)
class SupabaseRemoteChangeSource implements RemoteChangeSource {
  SupabaseRemoteChangeSource(this._client);

  final SupabaseClient _client;

  @override
  Future<List<JsonRow>> fetchChanges(
    String table, {
    required DateTime? since,
    required int offset,
    required int limit,
  }) => _guard(() {
    var query = _client.from(table).select();
    if (since != null) {
      query = query.gte('updated_at', since.toUtc().toIso8601String());
    }
    return query
        .order('updated_at', ascending: true)
        .order('id', ascending: true)
        .range(offset, offset + limit - 1);
  });

  @override
  Future<List<JsonRow>> fetchWhereIn(
    String table,
    String column,
    Iterable<String> values,
  ) {
    final list = values.toList();
    if (list.isEmpty) return Future.value(const []);
    return _guard(() => _client.from(table).select().inFilter(column, list));
  }

  @override
  Future<Set<String>> fetchIds(String table) async {
    final rows = await _guard(() => _client.from(table).select('id'));
    return {for (final r in rows) r['id'] as String};
  }

  @override
  Future<List<JsonRow>> push(List<JsonRow> changes) => _guard(() async {
    final result = await _client.rpc<List<dynamic>>(
      'push_changes',
      params: {'changes': changes},
    );
    return result.cast<JsonRow>();
  });

  /// Requests that take longer than this are treated as "offline", so a
  /// dead connection never leaves the sync spinner running for minutes.
  static const timeout = Duration(seconds: 15);

  Future<List<JsonRow>> _guard(Future<List<JsonRow>> Function() call) async {
    try {
      return await call().timeout(timeout);
    } on PostgrestException catch (e) {
      throw UnknownFailure(e.message);
    } catch (e) {
      if (isNetworkError(e)) throw NetworkFailure(e.toString());
      rethrow;
    }
  }
}
