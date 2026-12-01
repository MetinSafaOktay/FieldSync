import 'package:fieldsync/core/di/injection.dart';
import 'package:fieldsync/core/l10n/l10n.dart';
import 'package:fieldsync/features/sync/domain/entities/sync_issue.dart';
import 'package:fieldsync/features/sync/domain/repositories/sync_issue_repository.dart';
import 'package:fieldsync/features/sync/presentation/cubit/sync_cubit.dart';
import 'package:fieldsync/features/sync/presentation/cubit/sync_issues_cubit.dart';
import 'package:fieldsync/features/sync/presentation/pages/sync_issues_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxdart/rxdart.dart';

import '../../helpers/test_dependencies.dart';

class _FakeIssues implements SyncIssueRepository {
  // ignore: close_sinks
  final issues = BehaviorSubject<List<SyncIssue>>.seeded(const []);
  final List<String> calls = [];

  @override
  Stream<List<SyncIssue>> watchIssues() => issues.stream;

  @override
  Future<void> acceptServer(String issueId) async {
    calls.add('accept:$issueId');
    issues.add(issues.value.where((i) => i.id != issueId).toList());
  }

  @override
  Future<void> keepMine(String issueId) async {
    calls.add('keep:$issueId');
    issues.add(issues.value.where((i) => i.id != issueId).toList());
  }
}

void main() {
  late _FakeIssues repo;

  setUp(() async {
    await setUpTestDependencies();
    repo = _FakeIssues();
    getIt.registerFactory(() => SyncIssuesCubit(repo, getIt<SyncCubit>()));
  });
  tearDown(getIt.reset);

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: SyncIssuesPage(),
      ),
    );
    await tester.pumpAndSettle();
  }

  const cancelled = SyncIssue(
    id: 'x1',
    kind: SyncIssueKind.conflict,
    table: 'work_orders',
    rowId: 'w1',
    workOrderNumber: 'WO-1001',
    diffs: [
      FieldDiff(column: 'status', mine: 'completed', server: 'cancelled'),
    ],
  );

  testWidgets('shows both versions with human-readable values', (tester) async {
    repo.issues.add([cancelled]);
    await pump(tester);

    expect(find.text('WO-1001 · Status'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('On this device'), findsOneWidget);
  });

  testWidgets('"keep mine" is disabled when the server would refuse it', (
    tester,
  ) async {
    repo.issues.add([cancelled]);
    await pump(tester);

    final keep = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Keep mine'),
    );
    expect(keep.onPressed, isNull);

    await tester.tap(find.text('Use server version'));
    await tester.pumpAndSettle();

    expect(repo.calls, ['accept:x1']);
    expect(find.text('Nothing to review. All changes are synced.'), findsOne);
  });

  testWidgets('"keep mine" re-queues and triggers a sync', (tester) async {
    repo.issues.add([
      const SyncIssue(
        id: 'x2',
        kind: SyncIssueKind.conflict,
        table: 'checklist_items',
        rowId: 'i1',
        subject: 'Measure temperature',
        canKeepMine: true,
        diffs: [FieldDiff(column: 'is_done', mine: true, server: false)],
      ),
    ]);
    await pump(tester);
    expect(find.text('Ticked'), findsOneWidget);
    expect(find.text('Not ticked'), findsOneWidget);

    await tester.tap(find.text('Keep mine'));
    await tester.pumpAndSettle();

    expect(repo.calls, ['keep:x2']);
  });
}
