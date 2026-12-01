import 'dart:async';
import 'dart:typed_data';

import 'package:fieldsync/core/background/background_sync.dart';
import 'package:fieldsync/core/di/injection.dart';
import 'package:fieldsync/core/network/connectivity_service.dart';
import 'package:fieldsync/core/sync/pull_service.dart';
import 'package:fieldsync/core/sync/push_service.dart';
import 'package:fieldsync/core/sync/sync_engine.dart';
import 'package:fieldsync/core/utils/clock.dart';
import 'package:fieldsync/features/auth/domain/entities/app_user.dart';
import 'package:fieldsync/features/auth/domain/repositories/auth_repository.dart';
import 'package:fieldsync/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:fieldsync/features/auth/presentation/cubit/login_cubit.dart';
import 'package:fieldsync/features/settings/presentation/cubit/locale_cubit.dart';
import 'package:fieldsync/features/sync/presentation/cubit/sync_cubit.dart';
import 'package:fieldsync/features/work_orders/domain/entities/work_order.dart';
import 'package:fieldsync/features/work_orders/domain/entities/work_order_enums.dart';
import 'package:fieldsync/features/work_orders/domain/repositories/work_order_repository.dart';
import 'package:fieldsync/features/work_orders/presentation/bloc/work_order_detail_cubit.dart';
import 'package:fieldsync/features/work_orders/presentation/bloc/work_orders_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rxdart/rxdart.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository([this._user]);

  AppUser? _user;
  final _controller = StreamController<AppUser?>.broadcast();

  @override
  AppUser? get currentUser => _user;

  @override
  Stream<AppUser?> watchUser() => _controller.stream;

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    _controller.add(_user = AppUser(id: 'tech-1', email: email));
    return _user!;
  }

  @override
  Future<void> signOut() async => _controller.add(_user = null);
}

/// In-memory repository for widget tests (Drift's real async I/O does not
/// progress inside the fake async zone of `testWidgets`).
class FakeWorkOrderRepository implements WorkOrderRepository {
  // Lives as long as the test; nothing to clean up.
  // ignore: close_sinks
  final orders = BehaviorSubject<List<WorkOrder>>.seeded(const []);
  final checklists = <String, List<ChecklistItem>>{};

  @override
  Stream<List<WorkOrder>> watchAll() => orders.stream;

  @override
  Stream<WorkOrderDetail?> watchDetail(String id) => orders.stream.map((all) {
    final w = all.where((w) => w.id == id).firstOrNull;
    return w == null
        ? null
        : WorkOrderDetail(workOrder: w, checklist: checklists[id] ?? const []);
  });

  final List<String> actions = [];

  @override
  Future<void> advanceStatus(String workOrderId) async {
    actions.add('advance:$workOrderId');
    orders.add([
      for (final w in orders.value)
        w.id == workOrderId && w.status.next != null
            ? w.copyWith(status: w.status.next!, hasPendingChanges: true)
            : w,
    ]);
  }

  @override
  Future<void> setChecklistItemDone(
    String itemId, {
    required bool done,
  }) async => actions.add('check:$itemId:$done');

  @override
  Future<void> addNote(String workOrderId, String body) async =>
      actions.add('note:$workOrderId:$body');

  @override
  Future<void> addAttachment(
    String workOrderId,
    AttachmentKind kind,
    Uint8List bytes,
  ) async => actions.add('attach:$workOrderId:${kind.name}');
}

class MockPullService extends Mock implements PullService {}

class MockSyncEngine extends Mock implements SyncEngine {}

class FakeBackgroundScheduler implements BackgroundSyncScheduler {
  bool enabled = false;

  @override
  Future<void> enable() async => enabled = true;

  @override
  Future<void> disable() async => enabled = false;
}

class FakeConnectivity implements ConnectivityService {
  FakeConnectivity({this.online = true});

  bool online;
  final _changes = StreamController<bool>.broadcast();

  void set(bool value) {
    online = value;
    _changes.add(value);
  }

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> watchOnline() => _changes.stream;
}

class FixedClock extends Clock {
  FixedClock(this.value);
  final DateTime value;

  @override
  DateTime now() => value;
}

WorkOrder sampleWorkOrder({
  String id = 'w1',
  String title = 'Fix freezer',
  WorkOrderStatus status = WorkOrderStatus.assigned,
  DateTime? scheduledStart,
  String customerName = 'Kuzey Market',
}) => WorkOrder(
  id: id,
  number: 'WO-$id',
  title: title,
  description: 'Compressor check',
  status: status,
  priority: WorkOrderPriority.normal,
  scheduledStart: scheduledStart,
  customer: CustomerInfo(id: 'c-$id', name: customerName, address: 'Street 1'),
);

final class TestDeps {
  TestDeps(this.repository, this.engine, this.connectivity);
  final FakeWorkOrderRepository repository;
  final MockSyncEngine engine;
  final FakeConnectivity connectivity;
}

const emptySync = SyncResult(
  push: PushResult(),
  pull: PullResult(rowsApplied: 0, rowsPruned: 0),
);

/// Registers the app's dependencies with in-memory fakes.
Future<TestDeps> setUpTestDependencies({AppUser? user, DateTime? now}) async {
  await getIt.reset();
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final clock = FixedClock(now ?? DateTime(2026, 12, 1, 9));
  final auth = FakeAuthRepository(user);
  final repository = FakeWorkOrderRepository();
  final engine = MockSyncEngine();
  final connectivity = FakeConnectivity();
  when(engine.sync).thenAnswer((_) async => emptySync);
  when(
    engine.watchOutbox,
  ).thenAnswer((_) => Stream.value(const OutboxSummary()));

  getIt
    ..registerSingleton<Clock>(clock)
    ..registerSingleton<AuthRepository>(auth)
    ..registerSingleton<WorkOrderRepository>(repository)
    ..registerSingleton(LocaleCubit(prefs))
    ..registerSingleton(AuthCubit(auth))
    ..registerSingleton(
      SyncCubit(engine, prefs, clock, connectivity, FakeBackgroundScheduler()),
    )
    ..registerFactory(() => LoginCubit(auth))
    ..registerFactory(() => WorkOrdersBloc(repository, clock))
    ..registerFactory(() => WorkOrderDetailCubit(repository));

  return TestDeps(repository, engine, connectivity);
}
