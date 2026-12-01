import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/app_config.dart';
import 'dispatcher/app.dart';
import 'dispatcher/di.dart';

/// Entry point of the dispatcher (office) web panel:
/// `flutter run -d chrome -t lib/main_dispatcher.dart --dart-define-from-file=env/dev.json`
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppConfig.assertConfigured();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabasePublishableKey,
  );
  await configureDispatcherDependencies();
  runApp(const DispatcherApp());
}
