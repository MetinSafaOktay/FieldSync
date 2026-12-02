import 'package:fieldsync/core/di/injection.dart';
import 'package:fieldsync/core/error/failures.dart';
import 'package:fieldsync/core/l10n/l10n.dart';
import 'package:fieldsync/dispatcher/domain/entities/dispatch_entities.dart';
import 'package:fieldsync/dispatcher/domain/repositories/dispatch_repository.dart';
import 'package:fieldsync/dispatcher/presentation/customers/customer_form_dialog.dart';
import 'package:fieldsync/dispatcher/presentation/customers/customers_cubit.dart';
import 'package:fieldsync/dispatcher/presentation/form/work_order_form_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_dispatch_repository.dart';

void main() {
  late FakeDispatchRepository repository;

  setUp(() {
    repository = FakeDispatchRepository()
      ..customersList = const [
        Customer(
          id: 'c1',
          name: 'Kuzey Market',
          address: 'Kadıköy',
          phone: '+90 212 555 01 01',
        ),
        Customer(
          id: 'c2',
          name: 'Ege Lojistik',
          address: 'Çiğli, İzmir',
          email: 'bakim@ege.test',
        ),
      ];
  });
  tearDown(() => repository.close());

  group('CustomersCubit', () {
    test('loads and searches every field', () async {
      final cubit = CustomersCubit(repository);
      await cubit.load();
      expect(cubit.state.status, CustomersStatus.ready);

      cubit.setQuery('izmir');
      expect(cubit.state.visible.map((c) => c.id), ['c2']);
      cubit.setQuery('555');
      expect(cubit.state.visible.map((c) => c.id), ['c1']);
      cubit.setQuery('ege.test');
      expect(cubit.state.visible.map((c) => c.id), ['c2']);
      await cubit.close();
    });

    test('merges a saved customer in name order', () async {
      final cubit = CustomersCubit(repository);
      await cubit.load();
      cubit
        ..saved(const Customer(id: 'c3', name: 'Al Noor', address: 'Dubai'))
        ..saved(
          const Customer(id: 'c1', name: 'Zeta Market', address: 'Kadıköy'),
        );
      expect(cubit.state.customers.map((c) => c.name), [
        'Al Noor',
        'Ege Lojistik',
        'Zeta Market',
      ]);
      await cubit.close();
    });
  });

  group('CustomerFormCubit', () {
    const draft = CustomerDraft(name: 'Yeni A.Ş.', address: 'Beşiktaş');

    test('creates a customer', () async {
      final cubit = CustomerFormCubit(repository);
      await cubit.submit(draft);
      expect(repository.createdCustomers, [draft]);
      expect(cubit.state.saved?.name, 'Yeni A.Ş.');
      await cubit.close();
    });

    test('edits at the loaded version and reports stale writes', () async {
      final cubit = CustomerFormCubit(
        repository,
        editing: const Customer(
          id: 'c1',
          name: 'Kuzey Market',
          address: 'Kadıköy',
          version: 4,
        ),
      );
      repository.nextWriteFailure = const StaleWriteFailure();
      await cubit.submit(draft);
      expect(cubit.state.failure, const StaleWriteFailure());
      expect(cubit.state.saved, isNull);

      await cubit.submit(draft);
      expect(repository.updatedCustomers.single.$2, 4);
      expect(cubit.state.saved?.version, 5);
      await cubit.close();
    });
  });

  test('a customer added from the work order form can be picked', () async {
    final cubit = WorkOrderFormCubit(repository);
    await cubit.load();
    cubit.customerAdded(
      const Customer(id: 'c3', name: 'Al Noor', address: 'Dubai'),
    );
    expect(cubit.state.customers.first.id, 'c3');
    expect(cubit.state.status, FormStatus.ready);
    await cubit.close();
  });

  group('customer form dialog', () {
    setUp(() => getIt.registerSingleton<DispatchRepository>(repository));
    tearDown(getIt.reset);

    /// Opens the dialog; the returned function gives its result once closed.
    Future<Customer? Function()> open(WidgetTester tester) async {
      Customer? result;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showCustomerForm(context);
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return () => result;
    }

    testWidgets('requires a name and an address, checks the email', (
      tester,
    ) async {
      await open(tester);

      await tester.tap(find.text('Create'));
      await tester.pump();
      expect(find.text('Enter a name'), findsOneWidget);
      expect(find.text('Enter an address'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'x');
      await tester.tap(find.text('Create'));
      await tester.pump();
      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(repository.createdCustomers, isEmpty);
    });

    testWidgets('saves and returns the new customer', (tester) async {
      final result = await open(tester);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'),
        'Yeni A.Ş.',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Address'),
        'Beşiktaş',
      );
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(result()?.name, 'Yeni A.Ş.');
      expect(repository.createdCustomers.single.address, 'Beşiktaş');
    });
  });
}
