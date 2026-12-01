import 'package:get_it/get_it.dart';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../database/app_database.dart';
import 'injection.config.dart';

final GetIt getIt = GetIt.instance;

@InjectableInit()
Future<void> configureDependencies() => getIt.init();

@module
abstract class RegisterModule {
  @preResolve
  @singleton
  Future<SharedPreferences> get prefs => SharedPreferences.getInstance();

  /// Requires `Supabase.initialize` to have completed (see `main.dart`).
  @lazySingleton
  SupabaseClient get supabase => Supabase.instance.client;

  @LazySingleton(dispose: disposeDatabase)
  AppDatabase get database => AppDatabase();
}

Future<void> disposeDatabase(AppDatabase db) => db.close();
