import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

/// Returns null when the app has no Supabase configuration.
///
/// AppBootstrap.initialize() must complete before this provider is read.
/// Tests can override this provider with a test SupabaseClient.
final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  if (!AppConfig.hasSupabaseConfig) {
    return null;
  }

  return Supabase.instance.client;
});
