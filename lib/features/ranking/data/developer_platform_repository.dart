import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/developer_platform.dart';

class DeveloperPlatformRepository {
  DeveloperPlatformRepository(this._client);

  final SupabaseClient _client;

  Future<DeveloperRankSnapshot> fetchMyRank() async {
    final rows = await _client.rpc<List<dynamic>>('get_developer_rank');
    if (rows.isEmpty || rows.first is! Map) {
      return const DeveloperRankSnapshot.empty();
    }
    return DeveloperRankSnapshot.fromMap(
      Map<String, dynamic>.from(rows.first as Map),
    );
  }

  Future<List<DeveloperPlatformAccount>> fetchMyAccounts() async {
    final rows = await _client
        .from('developer_platform_accounts')
        .select(
          'id,platform,handle,profile_url,stats:developer_platform_stats(*)',
        )
        .order('platform');
    return rows
        .map(DeveloperPlatformAccount.fromMap)
        .toList(growable: false);
  }

  Future<void> syncAccounts(Map<String, String> handles) async {
    final accounts = handles.entries
        .where((entry) => entry.value.trim().isNotEmpty)
        .map((entry) => {
              'platform': entry.key,
              'handle': entry.value.trim(),
            })
        .toList(growable: false);
    if (accounts.isEmpty) {
      throw ArgumentError('Enter at least one coding profile handle.');
    }

    final response = await _client.functions.invoke(
      'sync-developer-platform-stats',
      body: {'accounts': accounts},
    );
    if (response.status < 200 || response.status >= 300) {
      final data = response.data;
      final message = data is Map
          ? data['error']?.toString()
          : null;
      throw StateError(message ?? 'Could not sync coding profiles.');
    }
    if (response.data is Map && (response.data as Map)['error'] != null) {
      throw StateError((response.data as Map)['error'].toString());
    }
  }
}
