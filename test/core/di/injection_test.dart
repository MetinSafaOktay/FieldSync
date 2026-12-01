import 'package:fieldsync/core/database/app_database.dart';
import 'package:fieldsync/core/di/injection.dart';
import 'package:fieldsync/core/sync/pull_service.dart';
import 'package:fieldsync/core/sync/remote_change_source.dart';
import 'package:fieldsync/core/utils/clock.dart';
import 'package:fieldsync/features/auth/domain/repositories/auth_repository.dart';
import 'package:fieldsync/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:fieldsync/features/auth/presentation/cubit/login_cubit.dart';
import 'package:fieldsync/features/settings/presentation/cubit/locale_cubit.dart';
import 'package:fieldsync/features/sync/presentation/cubit/sync_cubit.dart';
import 'package:fieldsync/features/work_orders/domain/repositories/work_order_repository.dart';
import 'package:fieldsync/features/work_orders/presentation/bloc/work_order_detail_cubit.dart';
import 'package:fieldsync/features/work_orders/presentation/bloc/work_orders_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Guards against a stale `injection.config.dart`: widget tests register
/// fakes by hand, so only this test notices a class missing from the
/// generated configuration.
void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await getIt.reset();
    await configureDependencies();
  });

  tearDown(getIt.reset);

  test('every app dependency is registered', () {
    expect(getIt.isRegistered<AppDatabase>(), isTrue);
    expect(getIt.isRegistered<Clock>(), isTrue);
    expect(getIt.isRegistered<RemoteChangeSource>(), isTrue);
    expect(getIt.isRegistered<PullService>(), isTrue);
    expect(getIt.isRegistered<AuthRepository>(), isTrue);
    expect(getIt.isRegistered<AuthCubit>(), isTrue);
    expect(getIt.isRegistered<LoginCubit>(), isTrue);
    expect(getIt.isRegistered<LocaleCubit>(), isTrue);
    expect(getIt.isRegistered<SyncCubit>(), isTrue);
    expect(getIt.isRegistered<WorkOrderRepository>(), isTrue);
    expect(getIt.isRegistered<WorkOrdersBloc>(), isTrue);
    expect(getIt.isRegistered<WorkOrderDetailCubit>(), isTrue);
  });
}
