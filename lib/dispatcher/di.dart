import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/di/injection.dart';
import '../features/auth/domain/repositories/auth_repository.dart';
import '../features/auth/presentation/cubit/auth_cubit.dart';
import '../features/auth/presentation/cubit/login_cubit.dart';
import '../features/settings/presentation/cubit/locale_cubit.dart';
import 'data/supabase_dispatch_repository.dart';
import 'data/supabase_dispatcher_auth_repository.dart';
import 'domain/repositories/dispatch_repository.dart';

/// The dispatcher panel's object graph. Registered by hand rather than
/// through the generated `configureDependencies`, which wires up the
/// technician app's offline stack (Drift, sync engine, background jobs)
/// that the always-online panel doesn't use. Shared widgets such as the
/// login page resolve their cubits from the same `getIt`.
Future<void> configureDispatcherDependencies() async {
  final prefs = await SharedPreferences.getInstance();
  final client = Supabase.instance.client;
  getIt
    ..registerSingleton<SharedPreferences>(prefs)
    ..registerSingleton<SupabaseClient>(client)
    ..registerLazySingleton<AuthRepository>(
      () => SupabaseDispatcherAuthRepository(client),
    )
    ..registerLazySingleton<DispatchRepository>(
      () => SupabaseDispatchRepository(client),
    )
    ..registerLazySingleton(() => LocaleCubit(prefs))
    ..registerLazySingleton(() => AuthCubit(getIt()))
    ..registerFactory(() => LoginCubit(getIt()));
}
