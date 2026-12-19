import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

abstract final class AppBootstrap {
  static Future<void> initialize() async {
    AppConfig.validateSupabaseConfiguration(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
    );

    if (!AppConfig.hasSupabaseConfig) {
      return;
    }

    await Supabase.initialize(
      url: AppConfig.supabaseUrl.trim(),
      publishableKey: AppConfig.supabasePublishableKey.trim(),
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );
  }
}
