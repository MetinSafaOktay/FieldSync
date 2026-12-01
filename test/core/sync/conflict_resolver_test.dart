import 'package:fieldsync/core/sync/conflict_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  MergeOutcome merge(
    Map<String, Object?> mine,
    Map<String, Object?>? base,
    Map<String, Object?> server,
  ) => ConflictResolver.merge(mine: mine, base: base, server: server);

  test('office edits to other columns merge silently', () {
    // The office rescheduled; the technician started the job.
    final result = merge(
      {'status': 'in_progress', 'started_at': '2026-12-01T09:05:00.000Z'},
      {'status': 'assigned', 'started_at': null},
      {
        'status': 'assigned',
        'started_at': null,
        'scheduled_start': '2026-12-01T13:00:00+00:00',
      },
    );

    expect(result, isA<MergeRebase>());
    final rebase = result as MergeRebase;
    expect(rebase.fields.keys, containsAll(['status', 'started_at']));
    expect(rebase.baseFields, {'status': 'assigned', 'started_at': null});
  });

  test('the same change on both sides needs nothing more', () {
    final result = merge({'is_done': true}, {'is_done': false}, {
      'is_done': true,
    });
    expect(result, isA<MergeDrop>());
  });

  test('different changes to the same column need the technician', () {
    // The office cancelled while the technician was completing.
    final result = merge(
      {'status': 'completed', 'completed_at': '2026-12-01T10:00:00.000Z'},
      {'status': 'in_progress', 'completed_at': null},
      {'status': 'cancelled', 'completed_at': null},
    );

    expect(result, isA<MergeManual>());
    expect((result as MergeManual).columns, ['status']);
  });

  test('timestamps follow their column instead of conflicting', () {
    // Someone ticked the item already, at another moment.
    final result = merge(
      {'is_done': true, 'done_at': '2026-12-01T09:10:00.000Z'},
      {'is_done': false, 'done_at': null},
      {'is_done': true, 'done_at': '2026-12-01T09:00:00+00:00'},
    );
    expect(result, isA<MergeDrop>());
  });

  test('a kept column keeps its timestamp', () {
    final result = merge(
      {'is_done': true, 'done_at': '2026-12-01T09:10:00.000Z'},
      {'is_done': false, 'done_at': null},
      // The office touched the item, but not the tick.
      {'is_done': false, 'done_at': '2026-11-30T08:00:00+00:00'},
    );
    expect(result, isA<MergeRebase>());
    expect((result as MergeRebase).fields, {
      'is_done': true,
      'done_at': '2026-12-01T09:10:00.000Z',
    });
  });

  test('without base values nothing can be merged automatically', () {
    final result = merge({'status': 'en_route'}, null, {'status': 'assigned'});
    expect(result, isA<MergeManual>());
  });

  test('timestamps compare as instants across encodings', () {
    expect(
      ConflictResolver.sameValue(
        '2026-12-01T09:05:00.000Z',
        '2026-12-01T09:05:00+00:00',
      ),
      isTrue,
    );
    expect(
      ConflictResolver.sameValue(
        '2026-12-01T12:05:00+03:00',
        '2026-12-01T09:05:00Z',
      ),
      isTrue,
    );
    expect(ConflictResolver.sameValue('1', 1), isFalse);
    expect(ConflictResolver.sameValue(41, 41.0), isTrue);
  });
}
