import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/supabase_client_provider.dart';
import '../data/trust_safety_repository.dart';

final trustSafetyRepositoryProvider = Provider<TrustSafetyRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : TrustSafetyRepository(client);
});
