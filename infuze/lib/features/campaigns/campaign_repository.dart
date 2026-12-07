import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import 'campaign_models.dart';

class CampaignRepository {
  CampaignRepository(this._api);
  final ApiClient _api;

  Future<BusinessDashboard> dashboard() async =>
      BusinessDashboard.fromJson(await _api.get('/business/dashboard'));

  Future<List<Campaign>> list() async =>
      ((await _api.get('/campaigns'))['campaigns'] as List)
          .map((e) => Campaign.fromJson(e as Map<String, dynamic>))
          .toList();

  /// getDetails(): one campaign with its match and shortlist counts.
  Future<Campaign> get(String campaignId) async => Campaign.fromJson(
    (await _api.get('/campaigns/$campaignId'))['campaign']
        as Map<String, dynamic>,
  );

  /// createCampaign() then generateRequirementProfile().
  Future<Campaign> create(CampaignDraft draft) async {
    final created = Campaign.fromJson(
      (await _api.post('/campaigns', draft.toJson()))['campaign']
          as Map<String, dynamic>,
    );
    final withProfile = await _api.post(
      '/campaigns/${created.id}/requirement-profile',
    );
    return Campaign.fromJson(withProfile['campaign'] as Map<String, dynamic>);
  }

  /// extractRequirements(text) → suggested form fields and where they came from.
  Future<({Map<String, dynamic> fields, String source})> autofill(
    String text,
  ) async {
    final data = await _api.post('/campaigns/autofill', {'text': text});
    return (
      fields: (data['fields'] as Map<String, dynamic>?) ?? {},
      source: data['source'] as String? ?? 'rules',
    );
  }

  /// requestRecommendations(): runs matching + prediction + explanations.
  Future<Recommendations> requestRecommendations(String campaignId) async =>
      Recommendations.fromJson(
        await _api.post('/campaigns/$campaignId/recommendations'),
      );

  Future<Recommendations> recommendations(String campaignId) async =>
      Recommendations.fromJson(
        await _api.get('/campaigns/$campaignId/recommendations'),
      );

  Future<CreatorMatch> match(String campaignId, String matchId) async =>
      CreatorMatch.fromJson(
        (await _api.get('/campaigns/$campaignId/matches/$matchId'))['match']
            as Map<String, dynamic>,
      );

  Future<List<ShortlistEntry>> shortlist(String campaignId) async =>
      _entries(await _api.get('/campaigns/$campaignId/shortlist'));

  Future<List<ShortlistEntry>> addToShortlist(
    String campaignId,
    String creatorId,
  ) async => _entries(
    await _api.post('/campaigns/$campaignId/shortlist', {
      'creatorId': creatorId,
    }),
  );

  Future<List<ShortlistEntry>> removeFromShortlist(
    String campaignId,
    String creatorId,
  ) async => _entries(
    await _api.delete('/campaigns/$campaignId/shortlist/$creatorId'),
  );

  List<ShortlistEntry> _entries(Map<String, dynamic> data) =>
      (data['shortlist'] as List)
          .map((e) => ShortlistEntry.fromJson(e as Map<String, dynamic>))
          .toList();
}

final campaignRepositoryProvider = Provider<CampaignRepository>(
  (ref) => CampaignRepository(ref.read(apiClientProvider)),
);

final dashboardProvider = FutureProvider.autoDispose<BusinessDashboard>(
  (ref) => ref.read(campaignRepositoryProvider).dashboard(),
);

final campaignListProvider = FutureProvider.autoDispose<List<Campaign>>(
  (ref) => ref.read(campaignRepositoryProvider).list(),
);

/// Saved recommendations for a campaign; `run()` asks the AI for fresh ones.
class RecommendationsController extends AsyncNotifier<Recommendations> {
  RecommendationsController(this.campaignId);
  final String campaignId;

  CampaignRepository get _repo => ref.read(campaignRepositoryProvider);

  @override
  Future<Recommendations> build() async {
    final saved = await _repo.recommendations(campaignId);
    // First visit after creating the campaign: generate automatically.
    if (saved.matches.isEmpty) return _repo.requestRecommendations(campaignId);
    return saved;
  }

  Future<void> run() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => _repo.requestRecommendations(campaignId),
    );
    ref.invalidate(campaignListProvider);
    ref.invalidate(dashboardProvider);
  }

  /// Adds or removes a creator from the shortlist and updates the list in place.
  Future<void> toggleShortlist(CreatorMatch m) async {
    if (m.shortlisted) {
      await _repo.removeFromShortlist(campaignId, m.creatorId);
    } else {
      await _repo.addToShortlist(campaignId, m.creatorId);
    }
    final current = state.value;
    if (current != null) {
      state = AsyncData(
        Recommendations(
          campaign: current.campaign,
          generatedAt: current.generatedAt,
          excludedHighRisk: current.excludedHighRisk,
          considered: current.considered,
          matches: [
            for (final x in current.matches)
              x.id == m.id ? x.copyWith(shortlisted: !m.shortlisted) : x,
          ],
        ),
      );
    }
    ref.invalidate(shortlistProvider(campaignId));
    ref.invalidate(matchDetailProvider((campaignId, m.id)));
    ref.invalidate(campaignListProvider);
  }
}

final recommendationsProvider = AsyncNotifierProvider.autoDispose
    .family<RecommendationsController, Recommendations, String>(
      RecommendationsController.new,
    );

final matchDetailProvider = FutureProvider.autoDispose
    .family<CreatorMatch, (String campaignId, String matchId)>(
      (ref, ids) => ref.read(campaignRepositoryProvider).match(ids.$1, ids.$2),
    );

final campaignDetailProvider = FutureProvider.autoDispose
    .family<Campaign, String>(
      (ref, campaignId) => ref.read(campaignRepositoryProvider).get(campaignId),
    );

final shortlistProvider = FutureProvider.autoDispose
    .family<List<ShortlistEntry>, String>(
      (ref, campaignId) =>
          ref.read(campaignRepositoryProvider).shortlist(campaignId),
    );
