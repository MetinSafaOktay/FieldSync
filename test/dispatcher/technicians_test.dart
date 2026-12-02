import 'dart:math';

import 'package:fieldsync/core/di/injection.dart';
import 'package:fieldsync/core/error/failures.dart';
import 'package:fieldsync/core/l10n/l10n.dart';
import 'package:fieldsync/dispatcher/domain/repositories/dispatch_repository.dart';
import 'package:fieldsync/dispatcher/presentation/technicians/technician_dialogs.dart';
import 'package:fieldsync/dispatcher/presentation/technicians/technicians_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_dispatch_repository.dart';

void main() {
  late FakeDispatchRepository repository;

  setUp(() => repository = FakeDispatchRepository());
  tearDown(() => repository.close());

  group('TechniciansCubit', () {
    test('loads the accounts', () async {
      final cubit = TechniciansCubit(repository);
      await cubit.load();
      expect(cubit.state.status, TechniciansStatus.ready);
      expect(cubit.state.accounts.map((a) => a.email), [
        'tech.ayse@fieldsync.test',
        'tech.omar@fieldsync.test',
      ]);
      await cubit.close();
    });

    test('deactivating reloads the list', () async {
      final cubit = TechniciansCubit(repository);
      await cubit.load();
      final omar = cubit.state.accounts[1];

      expect(await cubit.setActive(omar, active: false), isTrue);
      expect(repository.activeChanges, [('t2', false)]);
      expect(cubit.state.accounts[1].active, isFalse);
      await cubit.close();
    });

    test('keeps the reason when the server refuses', () async {
      final cubit = TechniciansCubit(repository);
      await cubit.load();
      repository.nextWriteFailure = const ValidationFailure(
        ValidationCode.hasOpenWorkOrders,
      );

      final ok = await cubit.setActive(cubit.state.accounts[0], active: false);
      expect(ok, isFalse);
      expect(
        cubit.state.actionFailure,
        const ValidationFailure(ValidationCode.hasOpenWorkOrders),
      );
      expect(cubit.state.busy, isFalse);

      cubit.clearError();
      expect(cubit.state.actionFailure, isNull);
      await cubit.close();
    });

    test('edits name and phone at the loaded version', () async {
      final cubit = TechniciansCubit(repository);
      await cubit.load();
      await cubit.update(
        cubit.state.accounts[0],
        fullName: 'Ayşe Yılmaz Kaya',
        phone: '+90 555',
      );
      expect(cubit.state.accounts[0].fullName, 'Ayşe Yılmaz Kaya');
      expect(cubit.state.accounts[0].version, 2);
      await cubit.close();
    });

    test('generated passwords are long and avoid look-alikes', () {
      final password = TechniciansCubit.generatePassword(Random(1));
      expect(
        password,
        matches(RegExp(r'^[A-Za-z2-9]{4}-[A-Za-z2-9]{4}-[A-Za-z2-9]{4}$')),
      );
      expect(password, isNot(matches(RegExp('[01OoIl]'))));
      expect(
        TechniciansCubit.generatePassword(),
        isNot(TechniciansCubit.generatePassword()),
      );
    });
  });

  group('technician form', () {
    late TechniciansCubit cubit;

    setUp(() async {
      getIt.registerSingleton<DispatchRepository>(repository);
      cubit = TechniciansCubit(repository);
      await cubit.load();
    });
    tearDown(() async {
      await cubit.close();
      await getIt.reset();
    });

    Future<void> openForm(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          home: BlocProvider.value(
            value: cubit,
            child: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showTechnicianForm(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('creates the account and shows its sign-in details once', (
      tester,
    ) async {
      await openForm(tester);
      final password = tester
          .widget<TextFormField>(
            find.widgetWithText(TextFormField, 'First password'),
          )
          .controller!
          .text;
      expect(password, hasLength(14), reason: 'prefilled with a strong one');

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'),
        'Can Demir',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'can@fieldsync.test',
      );
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(repository.createdTechnicians.single.email, 'can@fieldsync.test');
      expect(repository.createdTechnicians.single.password, password);
      expect(find.text('Sign-in details'), findsOneWidget);
      expect(find.textContaining(password), findsOneWidget);
    });

    testWidgets('an email that is taken is explained in the form', (
      tester,
    ) async {
      await openForm(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'),
        'Ayşe',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'tech.ayse@fieldsync.test',
      );
      repository.nextWriteFailure = const ValidationFailure(
        ValidationCode.emailTaken,
      );
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(
        find.text('An account with this email already exists.'),
        findsOneWidget,
      );
      expect(find.text('Sign-in details'), findsNothing);
    });

    testWidgets('short passwords are refused before sending', (tester) async {
      await openForm(tester);
      await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'Can');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'can@fieldsync.test',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'First password'),
        'short',
      );
      await tester.tap(find.text('Create'));
      await tester.pump();

      expect(repository.createdTechnicians, isEmpty);
    });
  });
}
