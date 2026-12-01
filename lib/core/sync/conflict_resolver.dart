/// Field-level three-way merge for a change the server answered with
/// `conflict` (the row moved on since `base_version`).
///
/// For every column the technician sent, compare three values:
///   base   - what the column held when the technician started editing
///   mine   - what the technician set
///   server - what the server holds now
///
/// * server == mine  -> already there, nothing to send for this column
/// * server == base  -> the office changed *other* columns; keep mine and
///                      resend on top of the new version
/// * otherwise       -> both sides changed the same column differently:
///                      a real conflict the technician has to decide
///
/// Columns are owned by one side (see `sync_writable_columns` on the server):
/// technicians only ever send their own columns, so office edits to schedule,
/// assignment or description merge silently. A real conflict needs the office
/// to have changed a technician column too, e.g. cancelling a work order the
/// technician is completing.
sealed class MergeOutcome {
  const MergeOutcome();
}

/// Nothing left to send; the server already has every value.
final class MergeDrop extends MergeOutcome {
  const MergeDrop();
}

/// Resend [fields] against the server's current version.
final class MergeRebase extends MergeOutcome {
  const MergeRebase(this.fields, this.baseFields);

  final Map<String, Object?> fields;

  /// The server's current values of those columns: the new base.
  final Map<String, Object?> baseFields;
}

/// The technician has to choose; [columns] changed on both sides.
final class MergeManual extends MergeOutcome {
  const MergeManual(this.columns);

  final List<String> columns;
}

enum _Verdict { resolved, keep, conflict }

abstract final class ConflictResolver {
  /// Timestamps that only record when their parent column changed.
  static const derivedFrom = {
    'started_at': 'status',
    'completed_at': 'status',
    'done_at': 'is_done',
  };

  static MergeOutcome merge({
    required Map<String, Object?> mine,
    required Map<String, Object?>? base,
    required Map<String, Object?> server,
  }) {
    // Entries recorded before base values were tracked cannot be merged.
    if (base == null) return MergeManual(mine.keys.toList());

    final keep = <String, Object?>{};
    final conflicts = <String>[];

    _Verdict verdict(String key) {
      final value = mine[key];
      final serverValue = server[key];
      if (sameValue(serverValue, value)) return _Verdict.resolved;
      if (base.containsKey(key) && sameValue(serverValue, base[key])) {
        return _Verdict.keep;
      }
      return _Verdict.conflict;
    }

    void apply(String key, _Verdict v) {
      switch (v) {
        case _Verdict.resolved:
          break;
        case _Verdict.keep:
          keep[key] = mine[key];
        case _Verdict.conflict:
          conflicts.add(key);
      }
    }

    // Independent columns first, then the timestamps that follow them.
    for (final key in mine.keys.where((k) => !derivedFrom.containsKey(k))) {
      apply(key, verdict(key));
    }
    for (final key in mine.keys.where(derivedFrom.containsKey)) {
      final parent = derivedFrom[key]!;
      if (!mine.containsKey(parent)) {
        apply(key, verdict(key));
      } else if (keep.containsKey(parent)) {
        keep[key] = mine[key];
      }
      // Parent resolved: the timestamp is moot. Parent in conflict: the
      // decision about the parent decides the timestamp too.
    }

    if (conflicts.isNotEmpty) return MergeManual(conflicts);
    if (keep.isEmpty) return const MergeDrop();
    return MergeRebase(keep, {for (final k in keep.keys) k: server[k]});
  }

  /// Equality across JSON encodings: timestamps compare as instants
  /// (`+00:00` from Postgres vs `Z` from Dart), numbers by value.
  static bool sameValue(Object? a, Object? b) {
    if (a == b) return true;
    if (a is num && b is num) return a == b;
    if (a is String && b is String) {
      final da = DateTime.tryParse(a);
      final db = DateTime.tryParse(b);
      if (da != null && db != null && a.contains('T') && b.contains('T')) {
        return da.isAtSameMomentAs(db);
      }
    }
    return false;
  }
}
