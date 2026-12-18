// Data classes for campaigns, AI matches, predictions and the shortlist.

int _int(Object? v) => (v as num?)?.toInt() ?? 0;
double _dbl(Object? v) => (v as num?)?.toDouble() ?? 0;

class Campaign {
  Campaign({
    required this.id,
    required this.name,
    this.product,
    this.description,
    required this.objective,
    required this.budget,
    required this.startDate,
    required this.endDate,
    required this.ageMin,
    required this.ageMax,
    required this.cities,
    required this.niches,
    required this.platform,
    required this.deliverables,
    required this.creatorCount,
    required this.optimizationGoal,
    required this.status,
    required this.hasRequirementProfile,
    required this.matchCount,
    required this.shortlistCount,
    this.planStatus,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String? product;
  final String? description;
  final String objective;
  final double budget;
  final DateTime startDate;
  final DateTime endDate;
  final int ageMin;
  final int ageMax;
  final List<String> cities;
  final List<String> niches;
  final String platform;
  final Map<String, int> deliverables;
  final int creatorCount;
  final String optimizationGoal;
  final String status;
  final bool hasRequirementProfile;
  final int matchCount;
  final int shortlistCount;
  /// Latest optimization plan: 'PROPOSED', 'ACCEPTED' or null (none yet).
  final String? planStatus;
  final DateTime createdAt;

  factory Campaign.fromJson(Map<String, dynamic> j) => Campaign(
    id: j['id'] as String,
    name: j['name'] as String,
    product: j['product'] as String?,
    description: j['description'] as String?,
    objective: j['objective'] as String,
    budget: _dbl(j['budget']),
    startDate: DateTime.parse(j['startDate'] as String),
    endDate: DateTime.parse(j['endDate'] as String),
    ageMin: _int(j['ageMin']),
    ageMax: _int(j['ageMax']),
    cities: (j['cities'] as List).cast<String>(),
    niches: (j['niches'] as List).cast<String>(),
    platform: j['platform'] as String,
    deliverables: (j['deliverables'] as Map).map(
      (k, v) => MapEntry(k as String, _int(v)),
    ),
    creatorCount: _int(j['creatorCount']),
    optimizationGoal: j['optimizationGoal'] as String,
    status: j['status'] as String,
    hasRequirementProfile: j['requirementProfile'] != null,
    matchCount: _int(j['matchCount']),
    shortlistCount: _int(j['shortlistCount']),
    planStatus: j['planStatus'] as String?,
    createdAt: DateTime.parse(j['createdAt'] as String),
  );
}

/// low / expected / high for one predicted metric.
class Range {
  Range(this.low, this.expected, this.high);
  final int low;
  final int expected;
  final int high;

  factory Range.fromJson(Map<String, dynamic> j) =>
      Range(_int(j['low']), _int(j['expected']), _int(j['high']));
}

class Prediction {
  Prediction({
    required this.reach,
    required this.engagement,
    required this.clicks,
    required this.conversions,
    required this.engagementRate,
    required this.confidence,
  });

  final Range reach;
  final Range engagement;
  final Range clicks;
  final Range conversions;
  final double engagementRate;
  final int confidence;

  factory Prediction.fromJson(Map<String, dynamic> j) => Prediction(
    reach: Range.fromJson(j['reach'] as Map<String, dynamic>),
    engagement: Range.fromJson(j['engagement'] as Map<String, dynamic>),
    clicks: Range.fromJson(j['clicks'] as Map<String, dynamic>),
    conversions: Range.fromJson(j['conversions'] as Map<String, dynamic>),
    engagementRate: _dbl(j['engagementRate']),
    confidence: _int(j['confidence']),
  );
}

/// One factor of the match score ("Niche fit 22% weight, scored 100").
class ScoreComponent {
  ScoreComponent({
    required this.key,
    required this.label,
    required this.weight,
    required this.score,
    required this.points,
  });

  final String key;
  final String label;
  final int weight;
  final double score;
  final double points;

  factory ScoreComponent.fromJson(Map<String, dynamic> j) => ScoreComponent(
    key: j['key'] as String,
    label: j['label'] as String,
    weight: _int(j['weight']),
    score: _dbl(j['score']),
    points: _dbl(j['points']),
  );
}

class MatchCreator {
  MatchCreator({
    required this.displayName,
    this.niche,
    this.location,
    this.handle,
    this.followers,
    this.pricePerPost,
    this.segment,
    this.riskLevel,
    this.overallScore,
  });

  final String displayName;
  final String? niche;
  final String? location;
  final String? handle;
  final int? followers;
  final double? pricePerPost;
  final String? segment;
  final String? riskLevel;
  final double? overallScore;

  factory MatchCreator.fromJson(Map<String, dynamic> j) => MatchCreator(
    displayName: j['displayName'] as String? ?? 'Creator',
    niche: j['niche'] as String?,
    location: j['location'] as String?,
    handle: j['handle'] as String?,
    followers: (j['followers'] as num?)?.toInt(),
    pricePerPost: (j['pricePerPost'] as num?)?.toDouble(),
    segment: j['segment'] as String?,
    riskLevel: j['riskLevel'] as String?,
    overallScore: (j['overallScore'] as num?)?.toDouble(),
  );
}

class CreatorMatch {
  CreatorMatch({
    required this.id,
    required this.creatorId,
    required this.rank,
    required this.matchScore,
    required this.creator,
    required this.breakdown,
    required this.strengths,
    required this.concerns,
    this.prediction,
    this.explanation,
    this.explanationSource,
    required this.shortlisted,
    this.facts = const {},
    this.audienceAgeShare,
  });

  final String id;
  final String creatorId;
  final int rank;
  final double matchScore;
  final MatchCreator creator;
  final List<ScoreComponent> breakdown;
  final List<String> strengths;
  final List<String> concerns;
  final Prediction? prediction;
  final String? explanation;
  final String? explanationSource;
  final bool shortlisted;
  final Map<String, dynamic> facts;
  final double? audienceAgeShare;

  ScoreComponent? component(String key) {
    for (final c in breakdown) {
      if (c.key == key) return c;
    }
    return null;
  }

  CreatorMatch copyWith({bool? shortlisted}) => CreatorMatch(
    id: id,
    creatorId: creatorId,
    rank: rank,
    matchScore: matchScore,
    creator: creator,
    breakdown: breakdown,
    strengths: strengths,
    concerns: concerns,
    prediction: prediction,
    explanation: explanation,
    explanationSource: explanationSource,
    shortlisted: shortlisted ?? this.shortlisted,
    facts: facts,
    audienceAgeShare: audienceAgeShare,
  );

  factory CreatorMatch.fromJson(Map<String, dynamic> j) {
    final facts = (j['facts'] as Map<String, dynamic>?) ?? const {};
    return CreatorMatch(
      id: j['id'] as String,
      creatorId: j['creatorId'] as String,
      rank: _int(j['rank']),
      matchScore: _dbl(j['matchScore']),
      creator: MatchCreator.fromJson(j['creator'] as Map<String, dynamic>),
      breakdown: (j['breakdown'] as List)
          .map((e) => ScoreComponent.fromJson(e as Map<String, dynamic>))
          .toList(),
      strengths: ((j['strengths'] as List?) ?? const []).cast<String>(),
      concerns: ((j['concerns'] as List?) ?? const []).cast<String>(),
      prediction: j['prediction'] == null
          ? null
          : Prediction.fromJson(j['prediction'] as Map<String, dynamic>),
      explanation: j['explanation'] as String?,
      explanationSource: j['explanationSource'] as String?,
      shortlisted: j['shortlisted'] as bool? ?? false,
      facts: facts,
      audienceAgeShare: (facts['audienceAgeShare'] as num?)?.toDouble(),
    );
  }
}

class Recommendations {
  Recommendations({
    required this.campaign,
    required this.matches,
    this.generatedAt,
    this.excludedHighRisk,
    this.considered,
  });

  final Campaign campaign;
  final List<CreatorMatch> matches;
  final DateTime? generatedAt;
  final int? excludedHighRisk;
  final int? considered;

  factory Recommendations.fromJson(Map<String, dynamic> j) {
    final stats = j['stats'] as Map<String, dynamic>?;
    return Recommendations(
      campaign: Campaign.fromJson(j['campaign'] as Map<String, dynamic>),
      matches: (j['matches'] as List)
          .map((e) => CreatorMatch.fromJson(e as Map<String, dynamic>))
          .toList(),
      generatedAt: j['generatedAt'] == null
          ? null
          : DateTime.parse(j['generatedAt'] as String),
      excludedHighRisk: (stats?['excludedHighRisk'] as num?)?.toInt(),
      considered: (stats?['considered'] as num?)?.toInt(),
    );
  }
}

class ShortlistEntry {
  ShortlistEntry({
    required this.creatorId,
    this.matchId,
    required this.displayName,
    this.niche,
    this.location,
    this.pricePerPost,
    this.matchScore,
    this.rank,
    this.riskLevel,
    this.segment,
    this.prediction,
  });

  final String creatorId;
  final String? matchId;
  final String displayName;
  final String? niche;
  final String? location;
  final double? pricePerPost;
  final double? matchScore;
  final int? rank;
  final String? riskLevel;
  final String? segment;
  final Prediction? prediction;

  factory ShortlistEntry.fromJson(Map<String, dynamic> j) => ShortlistEntry(
    creatorId: j['creatorId'] as String,
    matchId: j['matchId'] as String?,
    displayName: j['displayName'] as String? ?? 'Creator',
    niche: j['niche'] as String?,
    location: j['location'] as String?,
    pricePerPost: (j['pricePerPost'] as num?)?.toDouble(),
    matchScore: (j['matchScore'] as num?)?.toDouble(),
    rank: (j['rank'] as num?)?.toInt(),
    riskLevel: j['riskLevel'] as String?,
    segment: j['segment'] as String?,
    prediction: j['prediction'] == null
        ? null
        : Prediction.fromJson(j['prediction'] as Map<String, dynamic>),
  );
}

class BusinessDashboard {
  BusinessDashboard({
    required this.active,
    required this.live,
    required this.total,
    required this.proposals,
    required this.spendThisQuarter,
    required this.campaigns,
  });

  final int active;
  final int live;
  final int total;
  final int proposals;
  final double spendThisQuarter;
  final List<Campaign> campaigns;

  factory BusinessDashboard.fromJson(Map<String, dynamic> j) =>
      BusinessDashboard(
        active: _int(j['active']),
        live: _int(j['live']),
        total: _int(j['total']),
        proposals: _int(j['proposals']),
        spendThisQuarter: _dbl(j['spendThisQuarter']),
        campaigns: (j['campaigns'] as List)
            .map((e) => Campaign.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// Form values for a new campaign (POST /campaigns).
class CampaignDraft {
  String name = '';
  String? product;
  String? description;
  String objective = 'CONVERSIONS';
  double budget = 200000;
  DateTime startDate = DateTime.now().add(const Duration(days: 7));
  DateTime endDate = DateTime.now().add(const Duration(days: 37));
  int ageMin = 18;
  int ageMax = 30;
  List<String> cities = [];
  List<String> niches = [];
  String platform = 'instagram';
  Map<String, int> deliverables = {'REEL': 2, 'STORY': 3};
  int creatorCount = 3;
  String optimizationGoal = 'MAX_CONVERSIONS';

  static String _d(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
    'name': name,
    'product': product,
    'description': description,
    'objective': objective,
    'budget': budget,
    'startDate': _d(startDate),
    'endDate': _d(endDate),
    'ageMin': ageMin,
    'ageMax': ageMax,
    'cities': cities,
    'niches': niches,
    'platform': platform,
    'deliverables': deliverables,
    'creatorCount': creatorCount,
    'optimizationGoal': optimizationGoal,
  };
}
