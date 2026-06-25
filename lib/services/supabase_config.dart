/// Compile-time configuration, injected with `--dart-define`.
///
/// Example:
///   flutter run \
///     --dart-define=SUPABASE_URL=https://xyz.supabase.co \
///     --dart-define=SUPABASE_ANON_KEY=eyJhb...
///
/// These are intentionally NOT hard-coded so secrets stay out of source control.
class SupabaseConfig {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Name of the deployed Edge Function that proxies to the extractor service.
  static const String extractFunctionName = 'extract-link';

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
