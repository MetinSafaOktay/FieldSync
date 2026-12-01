/// Build-time configuration, provided with
/// `flutter run --dart-define-from-file=env/dev.json`.
abstract final class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static void assertConfigured() {
    if (supabaseUrl.isEmpty || supabasePublishableKey.isEmpty) {
      throw StateError(
        'Supabase is not configured. Run with '
        '--dart-define-from-file=env/dev.json (see env/example.json).',
      );
    }
  }
}
