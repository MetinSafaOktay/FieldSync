import 'package:fieldsync/core/di/injection.dart';
import 'package:fieldsync/core/l10n/l10n.dart';
import 'package:fieldsync/features/work_orders/domain/entities/work_order.dart';
import 'package:fieldsync/features/work_orders/domain/entities/work_order_enums.dart';
import 'package:fieldsync/features/work_orders/presentation/pages/work_order_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_dependencies.dart';

void main() {
  late TestDeps deps;

  setUp(() async => deps = await setUpTestDependencies());
  tearDown(getIt.reset);

  Future<void> pumpDetail(WidgetTester tester, WorkOrder order) async {
    deps.repository.orders.add([order]);
    deps.repository.checklists[order.id] = const [
      ChecklistItem(id: 'i1', label: 'Measure', isDone: true, position: 0),
      ChecklistItem(id: 'i2', label: 'Clean', isDone: false, position: 1),
    ];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: WorkOrderDetailPage(id: order.id),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the action button walks the status flow', (tester) async {
    await pumpDetail(tester, sampleWorkOrder());

    await tester.tap(find.text('Start travel'));
    await tester.pumpAndSettle();

    expect(deps.repository.actions, ['advance:w1']);
    expect(find.text('Start work'), findsOneWidget);
    expect(find.byTooltip('Waiting to sync'), findsWidgets);
  });

  testWidgets('completion is blocked while the checklist is open', (
    tester,
  ) async {
    await pumpDetail(
      tester,
      sampleWorkOrder(
        status: WorkOrderStatus.inProgress,
      ).copyWith(checklistDone: 1, checklistTotal: 2),
    );

    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
    expect(
      find.text('Tick every checklist item to complete the work order.'),
      findsOneWidget,
    );
  });

  testWidgets('ticking an item and adding a note reach the repository', (
    tester,
  ) async {
    await pumpDetail(
      tester,
      sampleWorkOrder(status: WorkOrderStatus.inProgress),
    );

    await tester.tap(find.byType(Checkbox).last);
    await tester.pump();

    // The notes field sits below the fold and is built lazily.
    await tester.scrollUntilVisible(
      find.byType(TextField),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Replaced the fan');
    await tester.tap(find.byTooltip('Add note'));
    await tester.pump();

    expect(deps.repository.actions, [
      'check:i2:true',
      'note:w1:Replaced the fan',
    ]);
  });
}
