import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:infuze/core/format.dart';
import 'package:infuze/core/theme/theme.dart';
import 'package:infuze/features/campaigns/campaign_models.dart';
import 'package:infuze/features/campaigns/campaign_repository.dart';
import 'package:infuze/features/campaigns/match_widgets.dart';
import 'package:infuze/features/home/business_home_screen.dart';
import 'package:infuze/features/home/role_shell.dart';
import 'package:infuze/features/profile/profile_models.dart';
import 'package:infuze/features/profile/profile_repository.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  List overrides = const [],
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...overrides],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ShellNav(goTo: (_) {}, child: child),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Campaign _campaign() => Campaign.fromJson({
  'id': 'c1',
  'name': 'Summer Glow Launch',
  'objective': 'CONVERSIONS',
  'budget': 200000,
  'startDate': '2026-12-10',
  'endDate': '2027-01-09',
  'ageMin': 18,
  'ageMax': 30,
  'cities': ['Karachi', 'Lahore'],
  'niches': ['Beauty'],
  'platform': 'instagram',
  'deliverables': {'REEL': 2, 'STORY': 3},
  'creatorCount': 3,
  'optimizationGoal': 'MAX_CONVERSIONS',
  'status': 'DRAFT',
  'requirementProfile': {'x': 1},
  'matchCount': 12,
  'shortlistCount': 2,
  'createdAt': '2026-12-03T10:00:00Z',
});

CreatorMatch _match() => CreatorMatch.fromJson({
  'id': 'm1',
  'creatorId': 'cr1',
  'rank': 1,
  'matchScore': 87.5,
  'creator': {
    'displayName': 'Ayla Noor',
    'handle': 'ayla.glow',
    'niche': 'Beauty',
    'location': 'Karachi',
    'followers': 142000,
    'segment': 'Rising Creator',
    'riskLevel': 'LOW',
  },
  'breakdown': [
    {
      'key': 'niche',
      'label': 'Niche fit',
      'weight': 22,
      'score': 100,
      'points': 22,
    },
    {
      'key': 'budget',
      'label': 'Budget fit',
      'weight': 15,
      'score': 64,
      'points': 9.6,
    },
  ],
  'strengths': ['Niche fit'],
  'concerns': [],
  'prediction': {
    'reach': {'low': 38000, 'expected': 41000, 'high': 45000},
    'engagement': {'low': 1800, 'expected': 2000, 'high': 2400},
    'clicks': {'low': 900, 'expected': 1000, 'high': 1100},
    'conversions': {'low': 80, 'expected': 88, 'high': 95},
    'engagementRate': 0.049,
    'confidence': 84,
  },
  'explanation':
      'Ayla Noor is a strong match because she creates Beauty content.',
  'explanationSource': 'template',
  'shortlisted': false,
  'facts': {'estimatedCost': 90000},
});

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('formatters', () {
    expect(Fmt.pkr(200000), 'Rs. 200,000');
    expect(Fmt.compact(350000), '350K');
    expect(Fmt.compact(1250000), '1.3M');
    expect(Fmt.pkrCompact(350000), 'Rs. 350K');
  });

  testWidgets('business dashboard shows the business name and its campaigns', (
    tester,
  ) async {
    await _pump(
      tester,
      const BusinessHomeScreen(),
      overrides: [
        businessProfileProvider.overrideWith(
          (ref) async => BusinessProfile(
            id: 'b1',
            email: 'ayesha@glowco.pk',
            businessName: 'GlowCo',
            industry: 'Beauty & Personal Care',
            location: 'Lahore',
            memberSince: DateTime(2026, 3),
            profileComplete: true,
          ),
        ),
        dashboardProvider.overrideWith(
          (ref) async => BusinessDashboard(
            active: 1,
            live: 0,
            total: 1,
            proposals: 0,
            spendThisQuarter: 350000,
            campaigns: [_campaign()],
          ),
        ),
      ],
    );
    expect(find.text('GlowCo'), findsOneWidget);
    expect(find.text('Create Campaign'), findsOneWidget);
    expect(find.text('Rs. 350K'), findsOneWidget);
    expect(find.text('Summer Glow Launch'), findsOneWidget);
    expect(find.text('2 shortlisted'), findsOneWidget);
  });

  testWidgets('match card shows forecast ranges, breakdown and explanation', (
    tester,
  ) async {
    await _pump(
      tester,
      SingleChildScrollView(
        child: MatchDetailCard(
          match: _match(),
          onShortlist: () {},
          onViewProfile: () {},
        ),
      ),
    );
    expect(find.text('Ayla Noor'), findsOneWidget);
    expect(find.text('38K–45K'), findsOneWidget); // reach range
    expect(find.text('84% CONFIDENCE'), findsOneWidget);
    expect(find.text('Niche fit'), findsOneWidget);
    expect(find.text('Budget fit'), findsOneWidget);
    expect(find.textContaining('strong match'), findsOneWidget);
    expect(find.text('Add to Shortlist'), findsOneWidget);
  });
}
