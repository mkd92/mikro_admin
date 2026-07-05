// test/core/supabase_client_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/core/supabase_client.dart';

void main() {
  group('resolveSupabaseConfig', () {
    test('returns a config when both values are provided', () {
      final config = resolveSupabaseConfig(
        url: 'https://example.supabase.co',
        anonKey: 'anon-key-123',
      );
      expect(config.url, 'https://example.supabase.co');
      expect(config.anonKey, 'anon-key-123');
    });

    test('throws when url is empty', () {
      expect(
        () => resolveSupabaseConfig(url: '', anonKey: 'anon-key-123'),
        throwsArgumentError,
      );
    });

    test('throws when anonKey is empty', () {
      expect(
        () => resolveSupabaseConfig(url: 'https://example.supabase.co', anonKey: ''),
        throwsArgumentError,
      );
    });
  });
}
