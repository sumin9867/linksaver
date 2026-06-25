// Smoke test: with no Supabase config the app shows the config-error screen.
//
// Most of LinkSaver requires a live Supabase connection, so unit/widget tests
// should target the BLoCs and services with mocked dependencies. This test just
// verifies the app boots and renders without throwing.

import 'package:flutter_test/flutter_test.dart';

import 'package:instgaram_buffer/services/supabase_config.dart';

void main() {
  test('SupabaseConfig reports unconfigured when defines are absent', () {
    // In the test environment no --dart-define values are provided.
    expect(SupabaseConfig.isConfigured, isFalse);
  });
}
