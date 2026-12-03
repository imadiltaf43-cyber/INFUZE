import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import 'intelligence_models.dart';

class IntelligenceRepository {
  IntelligenceRepository(this._api);
  final ApiClient _api;

  /// [creatorId] is a creator profile id, or "me" for the signed-in creator.
  Future<IntelligenceProfile> profile(String creatorId) async =>
      IntelligenceProfile.fromJson(
        await _api.get('/creator/$creatorId/intelligence'),
      );

  Future<void> analyze(String creatorId) =>
      _api.post('/creator/$creatorId/analyze');
}

final intelligenceRepositoryProvider = Provider<IntelligenceRepository>(
  (ref) => IntelligenceRepository(ref.read(apiClientProvider)),
);

final intelligenceProfileProvider = FutureProvider.autoDispose
    .family<IntelligenceProfile, String>(
      (ref, creatorId) =>
          ref.read(intelligenceRepositoryProvider).profile(creatorId),
    );
