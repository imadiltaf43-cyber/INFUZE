import '../campaigns/campaign_models.dart' show Range;

int _int(Object? v) => (v as num?)?.round() ?? 0;
double? _dbl(Object? v) => (v as num?)?.toDouble();

/// Optimization goals the ILP can maximise (Balanced mixes reach, conversions, engagement, match).
const optimizerGoals = {
  'MAX_REACH': 'Reach',
  'MAX_CONVERSIONS': 'Conversions',
  'MAX_ENGAGEMENT': 'Engagement',
  'BALANCED': 'Balanced',
};

/// What the business confirms or edits before optimizing (UC-08 step 2). Null = server default
/// (the campaign's own budget / creator count / goal; risk MEDIUM; shortlist if big enough).
class OptimizeConstraints {
  const OptimizeConstraints({
    this.goal,
    this.budget,
    this.creatorCount,
    this.riskLimit,
    this.source,
  });

  final String? goal;
  final double? budget;
  final int? creatorCount;
  final String? riskLimit; // LOW | MEDIUM
  final String? source; // shortlist | recommendations

  factory OptimizeConstraints.fromJson(Map<String, dynamic> j) =>
      OptimizeConstraints(
        goal: j['goal'] as String?,
        budget: _dbl(j['budget']),
        creatorCount: (j['creatorCount'] as num?)?.toInt(),
        riskLimit: j['riskLimit'] as String?,
        source: j['source'] as String?,
      );

  Map<String, dynamic> toJson() => {
    'goal': ?goal,
    'budget': ?budget,
    'creatorCount': ?creatorCount,
    'riskLimit': ?riskLimit,
    'source': ?source,
  };

  /// Applies a suggestion's change (e.g. {budget: 59475}) on top of these constraints.
  OptimizeConstraints merge(Map<String, dynamic> change) => OptimizeConstraints(
    goal: (change['goal'] as String?) ?? goal,
    budget: _dbl(change['budget']) ?? budget,
    creatorCount: (change['creatorCount'] as num?)?.toInt() ?? creatorCount,
    riskLimit: (change['riskLimit'] as String?) ?? riskLimit,
    source: (change['source'] as String?) ?? source,
  );
}

class PlanContribution {
  PlanContribution({
    required this.metric,
    required this.expected,
    required this.share,
    required this.costShare,
  });
  final String metric; // reach | conversions | engagement | value (balanced)
  final int expected;
  final double share;
  final double costShare;

  factory PlanContribution.fromJson(Map<String, dynamic> j) => PlanContribution(
    metric: j['metric'] as String,
    expected: _int(j['expected']),
    share: _dbl(j['share']) ?? 0,
    costShare: _dbl(j['costShare']) ?? 0,
  );
}

/// One candidate creator in the optimization: selected with its contribution, or left out
/// with the reason.
class PlanCandidate {
  PlanCandidate({
    required this.creatorId,
    required this.name,
    this.niche,
    this.location,
    this.segment,
    this.matchScore,
    this.riskLevel,
    this.cost,
    this.conversions,
    this.reach,
    required this.selected,
    this.contribution,
    this.reason,
  });

  final String creatorId;
  final String name;
  final String? niche;
  final String? location;
  final String? segment;
  final double? matchScore;
  final String? riskLevel;
  final int? cost;
  final Range? conversions;
  final Range? reach;
  final bool selected;
  final PlanContribution? contribution;
  final String? reason;

  factory PlanCandidate.fromJson(Map<String, dynamic> j) {
    final pred = j['prediction'] as Map<String, dynamic>?;
    Range? range(String k) => pred?[k] == null
        ? null
        : Range.fromJson(pred![k] as Map<String, dynamic>);
    return PlanCandidate(
      creatorId: j['creatorId'] as String,
      name: (j['name'] as String?) ?? 'Creator',
      niche: j['niche'] as String?,
      location: j['location'] as String?,
      segment: j['segment'] as String?,
      matchScore: _dbl(j['matchScore']),
      riskLevel: j['riskLevel'] as String?,
      cost: (j['cost'] as num?)?.round(),
      conversions: range('conversions'),
      reach: range('reach'),
      selected: j['selected'] as bool? ?? false,
      contribution: j['contribution'] == null
          ? null
          : PlanContribution.fromJson(j['contribution'] as Map<String, dynamic>),
      reason: j['reason'] as String?,
    );
  }
}

class PlanTotals {
  PlanTotals({
    required this.cost,
    required this.reach,
    required this.uniqueReach,
    required this.engagement,
    required this.clicks,
    required this.conversions,
    required this.uniqueReachEfficiency,
    this.engagementRate,
  });

  final int cost;
  final Range reach;
  final Range uniqueReach;
  final Range engagement;
  final Range clicks;
  final Range conversions;
  final double uniqueReachEfficiency;
  final double? engagementRate;

  factory PlanTotals.fromJson(Map<String, dynamic> j) {
    Range r(String k) => Range.fromJson(j[k] as Map<String, dynamic>);
    return PlanTotals(
      cost: _int(j['cost']),
      reach: r('reach'),
      uniqueReach: r('uniqueReach'),
      engagement: r('engagement'),
      clicks: r('clicks'),
      conversions: r('conversions'),
      uniqueReachEfficiency: _dbl(j['uniqueReachEfficiency']) ?? 1,
      engagementRate: _dbl(j['engagementRate']),
    );
  }
}

class PlanConstraint {
  PlanConstraint(this.label, this.met);
  final String label;
  final bool met;

  factory PlanConstraint.fromJson(Map<String, dynamic> j) =>
      PlanConstraint(j['label'] as String, j['met'] as bool? ?? true);
}

/// OptimizationPlan (SRDS class): the solved creator combination.
class OptimizationPlan {
  OptimizationPlan({
    required this.id,
    required this.status,
    required this.goal,
    required this.budgetLimit,
    required this.riskLimit,
    required this.creatorCount,
    required this.candidateSource,
    required this.totals,
    required this.constraints,
    required this.candidates,
    required this.solverStatus,
    this.solveMs,
  });

  final String id;
  final String status; // PROPOSED | ACCEPTED
  final String goal;
  final double budgetLimit;
  final String riskLimit;
  final int creatorCount;
  final String candidateSource;
  final PlanTotals totals;
  final List<PlanConstraint> constraints;
  final List<PlanCandidate> candidates;
  final String solverStatus;
  final int? solveMs;

  bool get accepted => status == 'ACCEPTED';
  List<PlanCandidate> get selected =>
      candidates.where((c) => c.selected).toList();

  factory OptimizationPlan.fromJson(Map<String, dynamic> j) {
    final solver = (j['solver'] as Map<String, dynamic>?) ?? const {};
    return OptimizationPlan(
      id: j['id'] as String,
      status: j['status'] as String,
      goal: j['goal'] as String,
      budgetLimit: _dbl(j['budgetLimit']) ?? 0,
      riskLimit: j['riskLimit'] as String,
      creatorCount: _int(j['creatorCount']),
      candidateSource: j['candidateSource'] as String,
      totals: PlanTotals.fromJson(j['totals'] as Map<String, dynamic>),
      constraints: ((j['constraints'] as List?) ?? const [])
          .map((e) => PlanConstraint.fromJson(e as Map<String, dynamic>))
          .toList(),
      candidates: ((j['candidates'] as List?) ?? const [])
          .map((e) => PlanCandidate.fromJson(e as Map<String, dynamic>))
          .toList(),
      solverStatus: (solver['status'] as String?) ?? 'Optimal',
      solveMs: (solver['solveMs'] as num?)?.toInt(),
    );
  }
}

class PlanSuggestion {
  PlanSuggestion(this.label, this.change);
  final String label;
  final Map<String, dynamic> change;

  factory PlanSuggestion.fromJson(Map<String, dynamic> j) => PlanSuggestion(
    j['label'] as String,
    (j['change'] as Map).cast<String, dynamic>(),
  );
}

/// What the optimizer screen shows: a plan, or why none exists (UC-08 exception).
class OptimizerState {
  OptimizerState({
    required this.constraints,
    this.plan,
    this.message,
    this.suggestions = const [],
    this.candidates = const [],
  });

  final OptimizeConstraints constraints;
  final OptimizationPlan? plan;
  final String? message; // set when no combination satisfies the constraints
  final List<PlanSuggestion> suggestions;
  final List<PlanCandidate> candidates;

  bool get feasible => plan != null;

  factory OptimizerState.fromJson(Map<String, dynamic> j) {
    final constraints = OptimizeConstraints.fromJson(
      (j['constraints'] as Map<String, dynamic>?) ?? const {},
    );
    if (j['feasible'] == true) {
      return OptimizerState(
        constraints: constraints,
        plan: OptimizationPlan.fromJson(j['plan'] as Map<String, dynamic>),
      );
    }
    return OptimizerState(
      constraints: constraints,
      message: j['message'] as String?,
      suggestions: ((j['suggestions'] as List?) ?? const [])
          .map((e) => PlanSuggestion.fromJson(e as Map<String, dynamic>))
          .toList(),
      candidates: ((j['candidates'] as List?) ?? const [])
          .map((e) => PlanCandidate.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  /// A saved plan (GET /plan) shown with the constraints it was solved with.
  factory OptimizerState.ofPlan(OptimizationPlan p) => OptimizerState(
    constraints: OptimizeConstraints(
      goal: p.goal,
      budget: p.budgetLimit,
      creatorCount: p.creatorCount,
      riskLimit: p.riskLimit,
      source: p.candidateSource,
    ),
    plan: p,
  );
}
