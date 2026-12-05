// Creator Intelligence Profile (GET /creator/:id/intelligence).

double? _d(Object? v) => (v as num?)?.toDouble();

class CreatorIntelligence {
  CreatorIntelligence({
    required this.audienceQuality,
    required this.engagementReliability,
    required this.reachReliability,
    required this.growthStability,
    required this.overallScore,
    required this.riskLevel,
    required this.riskSignals,
    required this.segment,
    this.engagementPercentile,
    this.historyScore,
    this.pastCampaigns = 0,
    this.confidence,
    this.limitedHistory = false,
    this.weeksOfData,
    this.updatedAt,
  });

  final double audienceQuality;
  final double engagementReliability;
  final double reachReliability;
  final double growthStability;
  final double overallScore;
  final String riskLevel;
  final List<String> riskSignals;
  final String segment;
  final double? engagementPercentile;
  final double? historyScore;
  final int pastCampaigns;
  final double? confidence;

  /// Under 4 weekly snapshots: growth and consistency are not measured yet.
  final bool limitedHistory;
  final int? weeksOfData;
  final DateTime? updatedAt;

  factory CreatorIntelligence.fromJson(Map<String, dynamic> j) =>
      CreatorIntelligence(
        audienceQuality: _d(j['audienceQuality']) ?? 0,
        engagementReliability: _d(j['engagementReliability']) ?? 0,
        reachReliability: _d(j['reachReliability']) ?? 0,
        growthStability: _d(j['growthStability']) ?? 0,
        overallScore: _d(j['overallScore']) ?? 0,
        riskLevel: j['riskLevel'] as String? ?? 'MEDIUM',
        riskSignals: ((j['riskSignals'] as List?) ?? const []).cast<String>(),
        segment: j['segment'] as String? ?? '',
        engagementPercentile: _d(j['engagementPercentile']),
        historyScore: _d(j['historyScore']),
        pastCampaigns: (j['pastCampaigns'] as num?)?.toInt() ?? 0,
        confidence: _d(j['confidence']),
        limitedHistory: j['limitedHistory'] as bool? ?? false,
        weeksOfData: (j['weeksOfData'] as num?)?.toInt(),
        updatedAt: j['updatedAt'] == null
            ? null
            : DateTime.parse(j['updatedAt'] as String),
      );
}

class SocialProfileInfo {
  SocialProfileInfo({
    required this.platform,
    required this.handle,
    required this.dataSource,
    this.lastSynced,
    this.followers,
  });

  final String platform;
  final String handle;
  final String dataSource;
  final DateTime? lastSynced;
  final int? followers;

  factory SocialProfileInfo.fromJson(Map<String, dynamic> j) =>
      SocialProfileInfo(
        platform: j['platform'] as String,
        handle: j['handle'] as String,
        dataSource: j['dataSource'] as String,
        lastSynced: j['lastSynced'] == null
            ? null
            : DateTime.parse(j['lastSynced'] as String),
        followers: (j['followers'] as num?)?.toInt(),
      );
}

class WeeklyPoint {
  WeeklyPoint(this.date, this.followers);
  final DateTime date;
  final int followers;
}

class RecentWeek {
  RecentWeek({
    required this.weekOf,
    required this.platform,
    required this.avgLikes,
    required this.avgComments,
    required this.avgReach,
    required this.posts,
  });

  final DateTime weekOf;
  final String platform;
  final int avgLikes;
  final int avgComments;
  final int avgReach;
  final int posts;
}

class IntelligenceProfile {
  IntelligenceProfile({
    required this.creatorId,
    required this.displayName,
    this.niche,
    this.location,
    required this.profiles,
    this.totalFollowers,
    this.monthlyGrowth,
    this.growth6m,
    this.engagementRate,
    this.intelligence,
    required this.followerHistory,
    required this.recentWeeks,
  });

  final String creatorId;
  final String displayName;
  final String? niche;
  final String? location;
  final List<SocialProfileInfo> profiles;
  final int? totalFollowers;
  final double? monthlyGrowth;
  final double? growth6m;
  final double? engagementRate;
  final CreatorIntelligence? intelligence;
  final List<WeeklyPoint> followerHistory;
  final List<RecentWeek> recentWeeks;

  String get primaryHandle =>
      profiles.isEmpty ? displayName : '@${profiles.first.handle}';

  factory IntelligenceProfile.fromJson(Map<String, dynamic> j) {
    final c = j['creator'] as Map<String, dynamic>;
    final s = j['summary'] as Map<String, dynamic>?;
    final profiles =
        (j['profiles'] as List)
            .map((e) => SocialProfileInfo.fromJson(e as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => (b.followers ?? 0).compareTo(a.followers ?? 0));
    return IntelligenceProfile(
      creatorId: c['id'] as String,
      displayName: c['displayName'] as String? ?? 'Creator',
      niche: c['niche'] as String?,
      location: c['location'] as String?,
      profiles: profiles,
      totalFollowers: (s?['totalFollowers'] as num?)?.toInt(),
      monthlyGrowth: _d(s?['monthlyGrowth']),
      growth6m: _d(s?['growth6m']),
      engagementRate: _d(s?['engagementRate']),
      intelligence: j['intelligence'] == null
          ? null
          : CreatorIntelligence.fromJson(
              j['intelligence'] as Map<String, dynamic>,
            ),
      followerHistory: (j['followerHistory'] as List)
          .map(
            (e) => WeeklyPoint(
              DateTime.parse(e['date'] as String),
              (e['followers'] as num).toInt(),
            ),
          )
          .toList(),
      recentWeeks: (j['recentPosts'] as List)
          .map(
            (e) => RecentWeek(
              weekOf: DateTime.parse(e['weekOf'] as String),
              platform: e['platform'] as String,
              avgLikes: (e['avgLikes'] as num).toInt(),
              avgComments: (e['avgComments'] as num).toInt(),
              avgReach: (e['avgReach'] as num).toInt(),
              posts: (e['posts'] as num?)?.toInt() ?? 0,
            ),
          )
          .toList(),
    );
  }
}
