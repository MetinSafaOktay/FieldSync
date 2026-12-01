import 'package:drift/native.dart';
import 'package:fieldsync/core/background/background_sync.dart';
import 'package:fieldsync/core/database/app_database.dart';
import 'package:fieldsync/core/di/injection.dart';
import 'package:fieldsync/core/files/local_file_store.dart';
import 'package:fieldsync/core/files/remote_file_store.dart';
import 'package:fieldsync/core/network/connectivity_service.dart';
import 'package:fieldsync/core/sync/outbox_writer.dart';
import 'package:fieldsync/core/sync/pull_service.dart';
import 'package:fieldsync/core/sync/push_service.dart';
import 'package:fieldsync/core/sync/remote_change_source.dart';
import 'package:fieldsync/core/sync/sync_engine.dart';
import 'package:fieldsync/core/sync/upload_service.dart';
import 'package:fieldsync/core/utils/clock.dart';
import 'package:fieldsync/features/auth/domain/repositories/auth_repository.dart';
import 'package:fieldsync/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:fieldsync/features/auth/presentation/cubit/login_cubit.dart';
import 'package:fieldsync/features/settings/presentation/cubit/locale_cubit.dart';
import 'package:fieldsync/features/sync/domain/repositories/sync_issue_repository.dart';
import 'package:fieldsync/features/sync/presentation/cubit/sync_cubit.dart';
import 'package:fieldsync/features/sync/presentation/cubit/sync_issues_cubit.dart';
import 'package:fieldsync/features/work_orders/domain/repositories/work_order_repository.dart';
import 'package:fieldsync/features/work_orders/presentation/bloc/work_order_detail_cubit.dart';
import 'package:fieldsync/features/work_orders/presentation/bloc/work_orders_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/test_dependencies.dart';

/// Guards the generated `injection.config.dart`. Widget tests register fakes
/// by hand, so only this test notices a class missing from the configuration
/// or a constructor parameter that cannot be resolved.
void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await getIt.reset();
    await configureDependencies();
    // Only the platform-bound leaves are swapped; everything above them is
    // built by the generated code.
    getIt
      ..allowReassignment = true
      ..registerSingleton<SupabaseClient>(
        SupabaseClient('http://localhost:54321', 'test-key'),
      )
      ..registerSingleton<AppDatabase>(AppDatabase(NativeDatabase.memory()))
      ..registerSingleton<ConnectivityService>(FakeConnectivity());
  });

  tearDown(() async {
    await getIt<AppDatabase>().close();
    await getIt.reset();
  });

  test('every app dependency can be constructed', () {
    getIt
      ..get<Clock>()
      ..get<RemoteChangeSource>()
      ..get<OutboxWriter>()
      ..get<PullService>()
      ..get<PushService>()
      ..get<LocalFileStore>()
      ..get<RemoteFileStore>()
      ..get<UploadService>()
      ..get<SyncEngine>()
      ..get<BackgroundSyncJob>()
      ..get<BackgroundSyncScheduler>()
      ..get<AuthRepository>()
      ..get<AuthCubit>()
      ..get<LoginCubit>()
      ..get<LocaleCubit>()
      ..get<SyncCubit>()
      ..get<SyncIssueRepository>()
      ..get<SyncIssuesCubit>()
      ..get<WorkOrderRepository>()
      ..get<WorkOrdersBloc>()
      ..get<WorkOrderDetailCubit>();
  });
}
