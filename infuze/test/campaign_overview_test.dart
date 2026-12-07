import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:infuze/core/theme/theme.dart';
import 'package:infuze/features/campaigns/campaign_models.dart';
import 'package:infuze/features/campaigns/campaign_overview_screen.dart';
import 'package:infuze/features/campaigns/campaign_repository.dart';

Campaign _campaign(String status, {int matches = 0, int shortlisted = 0}) =>
    Campaign.fromJson({
      'id': '4f2a9c10-1111-2222-3333-444455556666',
      'name': 'Summer Glow Launch',
      'objective': 'CONVERSIONS',
      'budget': 450000,
      'startDate': '2026-12-10',
      'endDate': '2027-01-10',
      'ageMin': 18,
      'ageMax': 30,
      'cities': ['Lahore', 'Karachi'],
      'niches': ['Beauty'],
      'platform': 'instagram',
      'deliverables': {'REEL': 2, 'STORY': 3},
      'creatorCount': 4,
      'optimizationGoal': 'MAX_CONVERSIONS',
      'status': status,
      'requirementProfile': {'ok': true},
      'matchCount': matches,
      'shortlistCount': shortlisted,
      'createdAt': '2026-12-01T10:00:00Z',
    });

Map<String, dynamic> _range(int e) => {'low': e - 100, 'expected': e, 'high': e + 100};

ShortlistEntry _entry(String id, String name) => ShortlistEntry.fromJson({
  'creatorId': id,
  'displayName': name,
  'prediction': {
    'reach': _range(20000),
    'engagement': _range(1500),
    'clicks': _range(400),
    'conversions': _range(150),
    'engagementRate': 4.2,
    'confidence': 78,
  },
});

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> pump(
    WidgetTester tester,
    Campaign c, [
    List<ShortlistEntry> shortlist = const [],
  ]) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campaignDetailProvider(c.id).overrideWith((ref) async => c),
          shortlistProvider(c.id).overrideWith((ref) async => shortlist),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: CampaignOverviewScreen(campaignId: c.id),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final mainList = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );

  testWidgets('draft campaign: requirement profile, step 2 and Match Now', (tester) async {
    await pump(tester, _campaign('DRAFT'));
    expect(find.text('Summer Glow Launch'), findsOneWidget);
    expect(find.text('Campaign ID: INF-4F2A'), findsOneWidget);
    expect(find.text('DRAFT'), findsOneWidget);
    expect(find.text('Requirement Profile'), findsOneWidget);
    expect(find.text('Rs. 450,000'), findsOneWidget);
    expect(find.text('Ready for AI Matching'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Match Now'), 200, scrollable: mainList);
    expect(find.text('Ready to match?'), findsOneWidget);
    expect(find.text('Available once live'), findsOneWidget);
  });

  testWidgets('matching campaign with shortlist: preview and record results', (
    tester,
  ) async {
    await pump(tester, _campaign('MATCHING', matches: 12, shortlisted: 2), [
      _entry('c1', 'Ayla Noor'),
      _entry('c2', 'Hamza Khan'),
    ]);
    expect(find.text('MATCHING'), findsOneWidget);
    expect(find.text('Recommendations Ready'), findsOneWidget);
    expect(find.text('Step 3 of 7'), findsNothing);
    await tester.scrollUntilVisible(find.text('2 Shortlisted Matches'), 200, scrollable: mainList);
    expect(find.text('Predicted Reach: 39.8K - 40.2K'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Record final results to rate the shortlisted creators'),
      200,
      scrollable: mainList,
    );
    expect(find.text('Ready to launch?'), findsOneWidget);
  });
}
