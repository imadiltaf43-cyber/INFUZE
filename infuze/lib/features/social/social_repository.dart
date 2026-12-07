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

/// What the platform API returned for a profile (last 30 days + totals).
class ProfileStats {
  ProfileStats({
    required this.followers,
    this.totalPosts,
    this.postsLast30Days = 0,
    this.likesLast30Days = 0,
    this.commentsLast30Days = 0,
    this.viewsLast30Days,
    this.avgLikes,
    this.avgReach,
    this.engagementRate,
    this.reachEstimated = false,
    this.likesHidden = false,
  });

  final int followers;
  final int? totalPosts;
  final int postsLast30Days;
  final int likesLast30Days;
  final int commentsLast30Days;
  final int? viewsLast30Days;
  final int? avgLikes;
  final int? avgReach;
  final double? engagementRate; // fraction per post
  final bool reachEstimated;
  final bool likesHidden;

  static int? _i(Object? v) => (v as num?)?.toInt();

  factory ProfileStats.fromJson(Map<String, dynamic> j) => ProfileStats(
    followers: _i(j['followers']) ?? 0,
    totalPosts: _i(j['totalPosts']),
    postsLast30Days: _i(j['postsLast30Days']) ?? 0,
    likesLast30Days: _i(j['likesLast30Days']) ?? 0,
    commentsLast30Days: _i(j['commentsLast30Days']) ?? 0,
    viewsLast30Days: _i(j['viewsLast30Days']),
    avgLikes: _i(j['avgLikes']),
    avgReach: _i(j['avgReach']),
    engagementRate: (j['engagementRate'] as num?)?.toDouble(),
    reachEstimated: j['reachEstimated'] as bool? ?? false,
    likesHidden: j['likesHidden'] as bool? ?? false,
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
    this.displayName,
    this.fetchStatus,
    this.fetchMessage,
    this.stats,
    this.detectedNiche,
    this.nicheConfidence,
  });

  final String id;
  final String platform;
  final String handle;
  final String url;
  final String dataSource; // api | manual | seed
  final DateTime? lastSynced;
  final LatestMetrics? latest;
  final String? displayName;
  final String? fetchStatus; // ok | unavailable | error (null = never tried)
  final String? fetchMessage; // why automatic data is not available
  final ProfileStats? stats; // only for data fetched from the platform
  final String? detectedNiche;
  final double? nicheConfidence;

  bool get hasData => latest != null;
  bool get isAutoSynced => dataSource == 'api';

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
    displayName: j['displayName'] as String?,
    fetchStatus: j['fetchStatus'] as String?,
    fetchMessage: j['fetchMessage'] as String?,
    stats: j['stats'] == null
        ? null
        : ProfileStats.fromJson(j['stats'] as Map<String, dynamic>),
    detectedNiche: j['detectedNiche'] as String?,
    nicheConfidence: (j['nicheConfidence'] as num?)?.toDouble(),
  );
}

/// Result of linking / refreshing / uploading: updated profiles, what happened when INFUZE
/// tried to fetch the platform data, and the recalculated intelligence.
class AnalyticsResult {
  AnalyticsResult({
    required this.profiles,
    this.overallScore,
    this.segment,
    this.analysisError,
    this.retrievalStatus,
    this.retrievalMessage,
    this.detectedNiche,
  });

  final List<SocialProfile> profiles;
  final double? overallScore;
  final String? segment;
  final String? analysisError;
  final String? retrievalStatus; // ok | unavailable | error (link / refresh only)
  final String? retrievalMessage;
  final String? detectedNiche;

  bool get fetched => retrievalStatus == 'ok';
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

  /// validateUrl() + saveProfile() + Retrieve Creator Data on the server.
  Future<AnalyticsResult> link(String platform, String url) async => _result(
    await _api.post('/creator/me/social-profiles', {
      'platform': platform,
      'url': url,
    }),
  );

  /// Fetch the platform data again now.
  Future<AnalyticsResult> refresh(String profileId) async => _result(
    await _api.post('/creator/me/social-profiles/$profileId/refresh', {}),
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
    final retrieval = data['retrieval'] as Map<String, dynamic>?;
    final niche = retrieval?['detectedNiche'] as Map<String, dynamic>?;
    return AnalyticsResult(
      profiles: _profiles(data),
      overallScore: (intel?['overallScore'] as num?)?.toDouble(),
      segment: intel?['segment'] as String?,
      analysisError: data['analysisError'] as String?,
      retrievalStatus: retrieval?['status'] as String?,
      retrievalMessage: retrieval?['message'] as String?,
      detectedNiche: niche?['niche'] as String?,
    );
  }
}

final socialRepositoryProvider = Provider<SocialRepository>(
  (ref) => SocialRepository(ref.read(apiClientProvider)),
);

final socialProfilesProvider = FutureProvider.autoDispose<List<SocialProfile>>(
  (ref) => ref.read(socialRepositoryProvider).list(),
);
