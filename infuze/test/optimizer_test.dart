import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:infuze/core/api_client.dart';
import 'package:infuze/core/theme/theme.dart';
import 'package:infuze/features/campaigns/campaign_models.dart';
import 'package:infuze/features/campaigns/campaign_repository.dart';
import 'package:infuze/features/optimization/optimization_models.dart';
import 'package:infuze/features/optimization/optimization_repository.dart';
import 'package:infuze/features/optimization/optimizer_screen.dart';

const _id = '4f2a9c10-1111-2222-3333-444455556666';

Map<String, dynamic> _r(int e) => {'low': e * 8 ~/ 10, 'expected': e, 'high': e * 13 ~/ 10};

Map<String, dynamic> _cand(String id, String name, int cost, int conv, double match,
        {bool selected = false, String? reason, double share = 0}) =>
    {
      'creatorId': id,
      'name': name,
      'cost': cost,
      'matchScore': match,
      'riskLevel': 'LOW',
      'prediction': {
        'reach': _r(conv * 300),
        'engagement': _r(conv * 20),
        'clicks': _r(conv * 4),
        'conversions': _r(conv),
      },
      'selected': selected,
      'contribution': selected
          ? {'metric': 'conversions', 'expected': conv, 'share': share, 'costShare': .3}
          : null,
      'reason': reason,
    };

Map<String, dynamic> _plan(String status) => {
  'id': 'p1',
  'status': status,
  'goal': 'MAX_CONVERSIONS',
  'budgetLimit': 100000,
  'riskLimit': 'MEDIUM',
  'creatorCount': 2,
  'candidateSource': 'shortlist',
  'totals': {
    'cost': 75000,
    'reach': _r(60000),
    'uniqueReach': _r(51000),
    'engagement': _r(4000),
    'clicks': _r(800),
    'conversions': _r(200),
    'uniqueReachEfficiency': .85,
    'engagementRate': .052,
  },
  'constraints': [
    {'label': 'Budget: Rs. 75,000 of Rs. 100,000', 'met': true},
    {'label': '2 creators selected', 'met': true},
  ],
  'solver': {'status': 'Optimal', 'solveMs': 40},
  'candidates': [
    _cand('a', 'Ayla N.', 45000, 120, 93, selected: true, share: .6),
    _cand('c', 'Hamza K.', 30000, 80, 86, selected: true, share: .4),
    _cand('b', 'Farhan', 45000, 85, 89,
        reason: 'Over budget: the plan would cost Rs. 120,000 with them'),
  ],
};

class _FakeRepo extends OptimizationRepository {
  _FakeRepo({this.saved}) : super(ApiClient());
  Map<String, dynamic>? saved;
  final runs = <Map<String, dynamic>>[];

  @override
  Future<OptimizationPlan?> plan(String campaignId) async =>
      saved == null ? null : OptimizationPlan.fromJson(saved!);

  @override
  Future<OptimizerState> optimize(String campaignId, OptimizeConstraints c) async {
    runs.add(c.toJson());
    if ((c.budget ?? 100000) < 20000) {
      return OptimizerState.fromJson({
        'feasible': false,
        'constraints': {...c.toJson(), 'creatorCount': 2},
        'message': 'The 2 most affordable creators cost Rs. 75,000 together, above the Rs. 10,000 budget.',
        'suggestions': [
          {'label': 'Increase budget to Rs. 75,000', 'change': {'budget': 75000}},
        ],
        'candidates': const [],
      });
    }
    return OptimizerState.fromJson({
      'feasible': true,
      'constraints': c.toJson(),
      'plan': _plan('PROPOSED'),
    });
  }

  @override
  Future<OptimizationPlan> accept(String campaignId, String planId) async =>
      OptimizationPlan.fromJson(_plan('ACCEPTED'));
}

Campaign _campaign() => Campaign.fromJson({
  'id': _id,
  'name': 'Summer Glow Launch',
  'objective': 'CONVERSIONS',
  'budget': 100000,
  'startDate': '2026-12-20',
  'endDate': '2027-01-20',
  'ageMin': 18,
  'ageMax': 30,
  'cities': ['Lahore'],
  'niches': ['Beauty'],
  'platform': 'instagram',
  'deliverables': {'REEL': 2},
  'creatorCount': 2,
  'optimizationGoal': 'MAX_CONVERSIONS',
  'status': 'MATCHING',
  'matchCount': 12,
  'shortlistCount': 3,
  'createdAt': '2026-12-01T10:00:00Z',
});

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> pump(WidgetTester tester, _FakeRepo repo) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          optimizationRepositoryProvider.overrideWithValue(repo),
          campaignDetailProvider(_id).overrideWith((ref) async => _campaign()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const OptimizerScreen(campaignId: _id),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final list = find.byType(Scrollable).first;

  testWidgets('first visit solves; plan shows bundle, totals, reasons; accept', (tester) async {
    final repo = _FakeRepo();
    await pump(tester, repo);

    expect(repo.runs, hasLength(1), reason: 'no saved plan → solve with campaign defaults');
    expect(find.text('Smart Optimizer'), findsOneWidget);
    expect(find.text('GLOBAL OPTIMUM FOUND'), findsOneWidget);
    expect(find.text('Recommended Bundle: Ayla N. + Hamza K.'), findsOneWidget);
    expect(find.text('Rs. 75K'), findsOneWidget);
    expect(find.text('85% Unique Reach Efficiency'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Farhan'), 300, scrollable: list);
    expect(find.text('2 Selected / 1 Excluded'), findsOneWidget);
    expect(find.text('Over budget: the plan would cost Rs. 120,000 with them'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Accept Plan'), 300, scrollable: list);
    await tester.tap(find.text('Accept Plan'));
    await tester.pumpAndSettle();
    expect(find.text('Proceed to Proposals'), findsOneWidget);
    expect(
      find.text('Plan accepted. Its creators are on your shortlist, ready for proposals.'),
      findsOneWidget,
    );
  });

  testWidgets('goal toggle re-solves with the new goal', (tester) async {
    final repo = _FakeRepo(saved: _plan('PROPOSED'));
    await pump(tester, repo);
    expect(repo.runs, isEmpty, reason: 'a saved plan is shown without solving');
    await tester.tap(find.text('Reach'));
    await tester.pumpAndSettle();
    expect(repo.runs.single['goal'], 'MAX_REACH');
  });

  testWidgets('no feasible plan explains why; a suggestion re-solves', (tester) async {
    final repo = _FakeRepo();
    await pump(tester, repo);

    // Edit Constraints → a budget too small for 2 creators.
    await tester.scrollUntilVisible(find.text('Edit Constraints'), 300, scrollable: list);
    await tester.ensureVisible(find.text('Edit Constraints'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Constraints'));
    await tester.pumpAndSettle();
    expect(find.text('Maximum risk level'.toUpperCase()), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '10000');
    await tester.tap(find.text('Optimize'));
    await tester.pumpAndSettle();
    expect(repo.runs.last['budget'], 10000);

    expect(find.text('NO FEASIBLE COMBINATION'), findsOneWidget);
    expect(find.textContaining('above the Rs. 10,000 budget'), findsOneWidget);
    await tester.tap(find.text('Increase budget to Rs. 75,000'));
    await tester.pumpAndSettle();
    expect(repo.runs.last['budget'], 75000);
    expect(find.text('GLOBAL OPTIMUM FOUND'), findsOneWidget);
  });
}
