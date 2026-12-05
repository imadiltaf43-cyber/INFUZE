import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';

/// Latest metrics snapshot of a social profile.
class LatestMetrics {
  LatestMetrics({
    required this.recordedAt,
    required this.followers,
    this.engagementRate,
    this.avgReach,
    this.postsPerWeek,
  });

  final DateTime recordedAt;
  final int followers;
  final double? engagementRate; // fraction, e.g. 0.048
  final int? avgReach;
  final int? postsPerWeek;

  factory LatestMetrics.fromJson(Map<String, dynamic> j) => LatestMetrics(
    recordedAt: DateTime.parse(j['recordedAt'] as String),
    followers: (j['followers'] as num).toInt(),
    engagementRate: (j['engagementRate'] as num?)?.toDouble(),
    avgReach: (j['avgReach'] as num?)?.toInt(),
    postsPerWeek: (j['postsPerWeek'] as num?)?.toInt(),
  );
}

/// A creator's linked Instagram / TikTok / YouTube profile (SRDS SocialProfile).
class SocialProfile {
  SocialProfile({
    required this.id,
    required this.platform,
    required this.handle,
    required this.url,
    required this.dataSource,
    this.lastSynced,
    this.latest,
  });

  final String id;
  final String platform;
  final String handle;
  final String url;
  final String dataSource; // api | manual | seed
  final DateTime? lastSynced;
  final LatestMetrics? latest;

  bool get hasData => latest != null;

  factory SocialProfile.fromJson(Map<String, dynamic> j) => SocialProfile(
    id: j['id'] as String,
    platform: j['platform'] as String,
    handle: j['handle'] as String,
    url: j['url'] as String,
    dataSource: j['dataSource'] as String,
    lastSynced: j['lastSynced'] == null
        ? null
        : DateTime.parse(j['lastSynced'] as String),
    latest: j['latest'] == null
        ? null
        : LatestMetrics.fromJson(j['latest'] as Map<String, dynamic>),
  );
}

/// Result of uploading analytics: updated profiles + the recalculated intelligence.
class AnalyticsResult {
  AnalyticsResult({
    required this.profiles,
    this.overallScore,
    this.segment,
    this.analysisError,
  });

  final List<SocialProfile> profiles;
  final double? overallScore;
  final String? segment;
  final String? analysisError;
}

List<SocialProfile> _profiles(Map<String, dynamic> data) =>
    (data['profiles'] as List)
        .map((e) => SocialProfile.fromJson(e as Map<String, dynamic>))
        .toList();

class SocialRepository {
  SocialRepository(this._api);
  final ApiClient _api;

  Future<List<SocialProfile>> list() async =>
      _profiles(await _api.get('/creator/me/social-profiles'));

  /// validateUrl() + saveProfile() on the server.
  Future<List<SocialProfile>> link(String platform, String url) async =>
      _profiles(
        await _api.post('/creator/me/social-profiles', {
          'platform': platform,
          'url': url,
        }),
      );

  /// Upload Creator Analytics; the server re-runs Creator Intelligence.
  Future<AnalyticsResult> uploadAnalytics(
    String profileId, {
    required int followers,
    required double monthlyReach,
    required double engagementRatePercent,
    int? postsPerMonth,
  }) async {
    final data = await _api.post(
      '/creator/me/social-profiles/$profileId/analytics',
      {
        'followers': followers,
        'monthlyReach': monthlyReach,
        'engagementRate': engagementRatePercent,
        'postsPerMonth': postsPerMonth,
      },
    );
    return _result(data);
  }

  Future<AnalyticsResult> remove(String profileId) async =>
      _result(await _api.delete('/creator/me/social-profiles/$profileId'));

  AnalyticsResult _result(Map<String, dynamic> data) {
    final intel = data['intelligence'] as Map<String, dynamic>?;
    return AnalyticsResult(
      profiles: _profiles(data),
      overallScore: (intel?['overallScore'] as num?)?.toDouble(),
      segment: intel?['segment'] as String?,
      analysisError: data['analysisError'] as String?,
    );
  }
}

final socialRepositoryProvider = Provider<SocialRepository>(
  (ref) => SocialRepository(ref.read(apiClientProvider)),
);

final socialProfilesProvider = FutureProvider.autoDispose<List<SocialProfile>>(
  (ref) => ref.read(socialRepositoryProvider).list(),
);
