import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import 'profile_models.dart';

class ProfileRepository {
  ProfileRepository(this._api);
  final ApiClient _api;

  Future<BusinessProfile> getBusiness() async => BusinessProfile.fromJson(
    (await _api.get('/profile/business'))['profile'] as Map<String, dynamic>,
  );

  Future<BusinessProfile> updateBusiness({
    required String businessName,
    String? industry,
    String? location,
    String? website,
  }) async => BusinessProfile.fromJson(
    (await _api.put('/profile/business', {
          'businessName': businessName,
          'industry': industry,
          'location': location,
          'website': website,
        }))['profile']
        as Map<String, dynamic>,
  );

  Future<CreatorProfile> getCreator() async => CreatorProfile.fromJson(
    (await _api.get('/profile/creator'))['profile'] as Map<String, dynamic>,
  );

  Future<CreatorProfile> updateCreator({
    required String displayName,
    String? niche, // null keeps the niche detected from linked profiles
    required String location,
    String? bio,
    double? pricePerPost,
  }) async => CreatorProfile.fromJson(
    (await _api.put('/profile/creator', {
          'displayName': displayName,
          'niche': niche,
          'location': location,
          'bio': bio,
          'pricePerPost': pricePerPost,
        }))['profile']
        as Map<String, dynamic>,
  );

  Future<Catalog> getCatalog() async =>
      Catalog.fromJson(await _api.get('/catalog'));
}

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.read(apiClientProvider)),
);

final businessProfileProvider = FutureProvider.autoDispose<BusinessProfile>(
  (ref) => ref.read(profileRepositoryProvider).getBusiness(),
);

final creatorProfileProvider = FutureProvider.autoDispose<CreatorProfile>(
  (ref) => ref.read(profileRepositoryProvider).getCreator(),
);

/// Lists rarely change: cache for the app's lifetime.
final catalogProvider = FutureProvider<Catalog>(
  (ref) => ref.read(profileRepositoryProvider).getCatalog(),
);
