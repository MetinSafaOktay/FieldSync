import 'package:fieldsync/app/app.dart';
import 'package:fieldsync/core/di/injection.dart';
import 'package:fieldsync/features/auth/domain/entities/app_user.dart';
import 'package:fieldsync/features/settings/presentation/cubit/locale_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_dependencies.dart';

void main() {
  setUp(
    () => setUpTestDependencies(
      user: const AppUser(id: 'tech-1', email: 'tech@fieldsync.test'),
    ),
  );
  tearDown(getIt.reset);

  Future<void> pumpWithLocale(WidgetTester tester, Locale locale) async {
    await getIt<LocaleCubit>().setLocale(locale);
    await tester.pumpWidget(const FieldSyncApp());
    await tester.pumpAndSettle();
  }

  TextDirection directionOf(WidgetTester tester) =>
      Directionality.of(tester.element(find.byType(Scaffold)));

  testWidgets('English renders left-to-right', (tester) async {
    await pumpWithLocale(tester, const Locale('en'));
    expect(find.text('Work orders'), findsOneWidget);
    expect(directionOf(tester), TextDirection.ltr);
  });

  testWidgets('Turkish renders left-to-right', (tester) async {
    await pumpWithLocale(tester, const Locale('tr'));
    expect(find.text('İş emirleri'), findsOneWidget);
    expect(directionOf(tester), TextDirection.ltr);
  });

  testWidgets('Arabic renders right-to-left', (tester) async {
    await pumpWithLocale(tester, const Locale('ar'));
    expect(find.text('أوامر العمل'), findsOneWidget);
    expect(directionOf(tester), TextDirection.rtl);
  });

  testWidgets('changing language in settings updates the app', (tester) async {
    await pumpWithLocale(tester, const Locale('en'));
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Türkçe'));
    await tester.pumpAndSettle();

    expect(find.text('Ayarlar'), findsOneWidget);
  });
}
