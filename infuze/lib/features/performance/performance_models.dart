import '../campaigns/campaign_models.dart';

int? _intN(Object? v) => (v as num?)?.toInt();
double? _dblN(Object? v) => (v as num?)?.toDouble();

/// Long-term creator intelligence from all past ratings (SFR-038).
class LongTermScore {
  LongTermScore({
    required this.campaigns,
    required this.score,
    required this.classification,
    this.trend,
  });

  final int campaigns;
  final double score;
  final String classification;
  final double? trend; // recent 3 campaigns vs earlier ones, in points

  factory LongTermScore.fromJson(Map<String, dynamic> j) => LongTermScore(
    campaigns: _intN(j['campaigns']) ?? 0,
    score: _dblN(j['score']) ?? 0,
    classification: j['classification'] as String? ?? '',
    trend: _dblN(j['trend']),
  );

  static LongTermScore? maybe(Object? j) => j is Map<String, dynamic>
      ? LongTermScore.fromJson(j)
      : null;
}

/// One creator's data-driven rating for one completed campaign (SRDS PerformanceRating).
class PerformanceRating {
  PerformanceRating({
    required this.id,
    this.campaignId,
    this.creatorId,
    this.creatorName,
    required this.campaignName,
    this.brandName,
    required this.platform,
    required this.objective,
    required this.deliverables,
    this.payout,
    required this.endedOn,
    required this.predicted,
    required this.actual,
    required this.overallScore,
    required this.classification,
    required this.components,
    required this.expectation,
    required this.performanceRatio,
    required this.verdict,
    required this.partialData,
  });

  final String id;
  final String? campaignId;
  final String? creatorId;
  final String? creatorName;
  final String campaignName;
  final String? brandName;
  final String platform;
  final String objective;
  final Map<String, int> deliverables;
  final double? payout;
  final DateTime endedOn;
  final Map<String, Range> predicted;
  final Map<String, int?> actual;
  final double overallScore;
  final String classification; // Excellent | Good | Average | Poor
  final Map<String, double?> components;
  final String expectation; // ABOVE | ON | BELOW
  final double performanceRatio;
  final String verdict;
  final bool partialData;

  /// The metric the campaign objective cares about most.
  String get primaryMetric => switch (objective) {
    'CONVERSIONS' || 'APP_INSTALLS' => 'conversions',
    'TRAFFIC' => 'clicks',
    'ENGAGEMENT' => 'engagement',
    _ => 'reach',
  };

  factory PerformanceRating.fromJson(Map<String, dynamic> j) =>
      PerformanceRating(
        id: j['id'] as String,
        campaignId: j['campaignId'] as String?,
        creatorId: j['creatorId'] as String?,
        creatorName: j['creatorName'] as String?,
        campaignName: j['campaignName'] as String,
        brandName: j['brandName'] as String?,
        platform: j['platform'] as String,
        objective: j['objective'] as String,
        deliverables: ((j['deliverables'] as Map?) ?? {}).map(
          (k, v) => MapEntry(k as String, (v as num).toInt()),
        ),
        payout: _dblN(j['payout']),
        endedOn: DateTime.parse(j['endedOn'] as String),
        predicted: (j['predicted'] as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, Range.fromJson(v as Map<String, dynamic>)),
        ),
        actual: (j['actual'] as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, _intN(v)),
        ),
        overallScore: _dblN(j['overallScore']) ?? 0,
        classification: j['classification'] as String,
        components: (j['components'] as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, _dblN(v)),
        ),
        expectation: j['expectation'] as String,
        performanceRatio: _dblN(j['performanceRatio']) ?? 1,
        verdict: j['verdict'] as String,
        partialData: j['partialData'] as bool? ?? false,
      );
}

/// View Performance History: long-term score, summary stats and every rating.
class PerformanceHistory {
  PerformanceHistory({
    required this.creatorName,
    this.niche,
    this.location,
    this.longTerm,
    required this.completedCampaigns,
    this.onTimeRate,
    this.aboveExpectationRate,
    required this.ratings,
  });

  final String creatorName;
  final String? niche;
  final String? location;
  final LongTermScore? longTerm;
  final int completedCampaigns;
  final double? onTimeRate;
  final double? aboveExpectationRate;
  final List<PerformanceRating> ratings; // newest first

  factory PerformanceHistory.fromJson(Map<String, dynamic> j) {
    final c = j['creator'] as Map<String, dynamic>;
    final s = j['stats'] as Map<String, dynamic>;
    return PerformanceHistory(
      creatorName: c['displayName'] as String? ?? 'Creator',
      niche: c['niche'] as String?,
      location: c['location'] as String?,
      longTerm: LongTermScore.maybe(j['longTerm']),
      completedCampaigns: _intN(s['completedCampaigns']) ?? 0,
      onTimeRate: _dblN(s['onTimeRate']),
      aboveExpectationRate: _dblN(s['aboveExpectationRate']),
      ratings: (j['ratings'] as List)
          .map((e) => PerformanceRating.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Campaign total for one metric: actual vs the summed predicted range.
class MetricTotal {
  MetricTotal(this.actual, this.range, this.status);
  final int actual;
  final Range range;
  final String status; // ABOVE | ON | BELOW
}

/// Final campaign evaluation (SFR-037) + every creator's rating.
class CampaignReport {
  CampaignReport({
    required this.campaignName,
    required this.status,
    this.expectation,
    this.summary,
    this.averageScore,
    this.totals = const {},
    required this.ratings,
  });

  final String campaignName;
  final String status;
  final String? expectation;
  final String? summary;
  final double? averageScore;
  final Map<String, MetricTotal> totals;
  final List<PerformanceRating> ratings;

  bool get evaluated => expectation != null;

  factory CampaignReport.fromJson(Map<String, dynamic> j) {
    final c = j['campaign'] as Map<String, dynamic>;
    final e = j['evaluation'] as Map<String, dynamic>?;
    final totals = (e?['totals'] as Map<String, dynamic>? ?? {}).map(
      (k, v) {
        final t = v as Map<String, dynamic>;
        return MapEntry(
          k,
          MetricTotal(
            _intN(t['actual']) ?? 0,
            Range.fromJson(t),
            t['status'] as String,
          ),
        );
      },
    );
    return CampaignReport(
      campaignName: c['name'] as String,
      status: c['status'] as String,
      expectation: e?['expectation'] as String?,
      summary: e?['summary'] as String?,
      averageScore: _dblN(e?['averageScore']),
      totals: totals,
      ratings: (j['ratings'] as List)
          .map((e) => PerformanceRating.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// One creator's final numbers, entered by the business.
class CreatorResultInput {
  CreatorResultInput({
    required this.creatorId,
    this.reach,
    this.engagement,
    this.clicks,
    this.conversions,
    this.deliverablesDelivered,
    this.daysLate,
    this.payout,
  });

  final String creatorId;
  final int? reach;
  final int? engagement;
  final int? clicks;
  final int? conversions;
  final int? deliverablesDelivered;
  final int? daysLate;
  final double? payout;

  Map<String, dynamic> toJson() => {
    'creatorId': creatorId,
    'reach': reach,
    'engagement': engagement,
    'clicks': clicks,
    'conversions': conversions,
    'deliverablesDelivered': deliverablesDelivered,
    'daysLate': daysLate,
    'payout': payout,
  };
}
