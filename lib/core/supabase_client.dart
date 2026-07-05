import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  const SupabaseConfig({required this.url, required this.anonKey});

  final String url;
  final String anonKey;
}

SupabaseConfig resolveSupabaseConfig({
  required String url,
  required String anonKey,
}) {
  if (url.isEmpty || anonKey.isEmpty) {
    throw ArgumentError(
      'SUPABASE_URL and SUPABASE_ANON_KEY must be provided via --dart-define',
    );
  }
  return SupabaseConfig(url: url, anonKey: anonKey);
}

class AppSupabase {
  static Future<void> init() async {
    const url = String.fromEnvironment('SUPABASE_URL');
    const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
    final config = resolveSupabaseConfig(url: url, anonKey: anonKey);
    await Supabase.initialize(url: config.url, anonKey: config.anonKey);
  }

  static SupabaseClient get client => Supabase.instance.client;
}
