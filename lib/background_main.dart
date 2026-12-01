import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmanager/workmanager.dart';

import 'core/background/background_sync.dart';
import 'core/config/app_config.dart';
import 'core/di/injection.dart';

/// Entry point of the background isolate started by the OS (Android
/// WorkManager / iOS BGTaskScheduler). It has no UI and its own copy of
/// every singleton, so it sets up Supabase and DI from scratch; the
/// database itself is shared with the UI isolate.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, _) async {
    DartPluginRegistrant.ensureInitialized();
    try {
      if (!getIt.isRegistered<BackgroundSyncJob>()) {
        await Supabase.initialize(
          url: AppConfig.supabaseUrl,
          publishableKey: AppConfig.supabasePublishableKey,
        );
        await configureDependencies();
      }
      return await getIt<BackgroundSyncJob>().run();
    } catch (e, s) {
      debugPrint('background task $task crashed: $e\n$s');
      return false;
    }
  });
}
