import 'package:fieldsync/core/di/injection.dart';
import 'package:fieldsync/core/l10n/l10n.dart';
import 'package:fieldsync/dispatcher/domain/entities/dispatch_entities.dart';
import 'package:fieldsync/dispatcher/domain/repositories/dispatch_repository.dart';
import 'package:fieldsync/dispatcher/presentation/board/board_cubit.dart';
import 'package:fieldsync/dispatcher/presentation/board/board_page.dart';
import 'package:fieldsync/features/auth/domain/entities/app_user.dart';
import 'package:fieldsync/features/auth/domain/repositories/auth_repository.dart';
import 'package:fieldsync/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:fieldsync/features/settings/presentation/cubit/locale_cubit.dart';
import 'package:fieldsync/features/work_orders/domain/entities/work_order_enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_dispatch_repository.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late FakeDispatchRepository repository;
  late BoardCubit board;

  final orders = [
    boardWorkOrder(id: '1', number: 'WO-1001', title: 'Cooler repair'),
    boardWorkOrder(
      id: '2',
      number: 'WO-1002',
      title: 'Generator test',
      assigneeId: null,
    ),
    boardWorkOrder(
      id: '3',
      number: 'WO-1003',
      title: 'Old job',
      status: WorkOrderStatus.completed,
    ),
  ];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    repository = FakeDispatchRepository();
    getIt.registerSingleton<DispatchRepository>(repository);
    board = BoardCubit(repository);
  });

  tearDown(() async {
    await board.close();
    await repository.close();
    await getIt.reset();
  });

  Future<void> pumpBoard(
    WidgetTester tester, {
    String location = '/',
    WorkOrderDetails? details,
  }) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final auth = _MockAuthRepository();
    when(
      () => auth.currentUser,
    ).thenReturn(const AppUser(id: 'd1', email: 'dispatch@fieldsync.test'));
    when(auth.watchUser).thenAnswer((_) => const Stream.empty());
    final prefs = await SharedPreferences.getInstance();

    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const BoardPage(),
          routes: [
            GoRoute(
              path: 'work-orders/:id',
              builder: (_, state) =>
                  BoardPage(selectedId: state.pathParameters['id']),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => LocaleCubit(prefs)),
          BlocProvider(create: (_) => AuthCubit(auth)),
          BlocProvider.value(value: board),
        ],
        child: MaterialApp.router(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          routerConfig: router,
        ),
      ),
    );
    await board.start();
    repository.board.add(orders);
    // Build the rows (and the detail panel, which subscribes to its
    // details) before sending details; the streams are broadcast.
    await tester.pump();
    if (details != null) repository.details.add(details);
    await tester.pumpAndSettle();
  }

  testWidgets('lists open work orders with their technician', (tester) async {
    await pumpBoard(tester);

    expect(find.text('Cooler repair'), findsOneWidget);
    expect(find.text('Generator test'), findsOneWidget);
    expect(find.text('Old job'), findsNothing);
    // Sidebar entry and the row of WO-1001.
    expect(find.text('Ayşe Yılmaz'), findsNWidgets(2));
  });

  testWidgets('the sidebar narrows the board to unassigned work', (
    tester,
  ) async {
    await pumpBoard(tester);

    await tester.tap(find.widgetWithText(ListTile, 'Unassigned'));
    await tester.pumpAndSettle();

    expect(find.text('Generator test'), findsOneWidget);
    expect(find.text('Cooler repair'), findsNothing);
  });

  testWidgets('a selected work order opens with its checklist', (tester) async {
    await pumpBoard(
      tester,
      location: '/work-orders/1',
      details: const WorkOrderDetails(
        checklist: [
          DetailChecklistItem(
            id: 'i1',
            label: 'Measure temperature',
            isDone: true,
            position: 0,
          ),
        ],
      ),
    );

    expect(find.text('Measure temperature'), findsOneWidget);
    expect(find.text('Edit work order'), findsOneWidget);
    expect(find.text('Cancel work order'), findsOneWidget);
  });

  testWidgets('cancelling asks first and sends the loaded version', (
    tester,
  ) async {
    await pumpBoard(
      tester,
      location: '/work-orders/1',
      details: const WorkOrderDetails(),
    );

    await tester.tap(find.text('Cancel work order'));
    await tester.pumpAndSettle();
    expect(repository.statusChanges, isEmpty);

    await tester.tap(find.widgetWithText(FilledButton, 'Cancel work order'));
    await tester.pumpAndSettle();
    expect(repository.statusChanges, [('1', 1, WorkOrderStatus.cancelled)]);
  });
}
