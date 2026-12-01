import 'package:fieldsync/app/app.dart';
import 'package:fieldsync/core/di/injection.dart';
import 'package:fieldsync/core/l10n/bidi.dart';
import 'package:fieldsync/core/sync/pull_service.dart';
import 'package:fieldsync/features/settings/presentation/cubit/locale_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/test_dependencies.dart';

void main() {
  tearDown(getIt.reset);

  testWidgets('signed-out users land on login, then see synced work', (
    tester,
  ) async {
    final deps = await setUpTestDependencies();
    // Simulate the first pull filling the local database.
    when(deps.pull.pull).thenAnswer((_) async {
      deps.repository.orders.add([
        sampleWorkOrder(scheduledStart: DateTime(2026, 12, 1, 10)),
      ]);
      return const PullResult(rowsApplied: 1, rowsPruned: 0);
    });
    await getIt<LocaleCubit>().setLocale(const Locale('en'));

    await tester.pumpWidget(const FieldSyncApp());
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    verifyNever(deps.pull.pull);

    await tester.enterText(
      find.byType(TextFormField).first,
      'tech@fieldsync.test',
    );
    await tester.enterText(find.byType(TextFormField).last, 'secret');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    verify(deps.pull.pull).called(1);
    expect(find.text('Work orders'), findsOneWidget);
    expect(find.text('Fix freezer'.isolated), findsOneWidget);

    await tester.tap(find.text('Fix freezer'.isolated));
    await tester.pumpAndSettle();
    expect(find.text('WO-w1'), findsOneWidget);
    expect(find.text('Kuzey Market'.isolated), findsOneWidget);
  });

  testWidgets('login form validates input before submitting', (tester) async {
    await setUpTestDependencies();
    await getIt<LocaleCubit>().setLocale(const Locale('en'));

    await tester.pumpWidget(const FieldSyncApp());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();

    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
  });
}
