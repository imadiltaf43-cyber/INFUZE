import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:infuze/core/theme/theme.dart';
import 'package:infuze/features/performance/performance_history_screen.dart';
import 'package:infuze/features/performance/performance_models.dart';
import 'package:infuze/features/performance/performance_repository.dart';
import 'package:infuze/features/social/connect_socials_screen.dart';
import 'package:infuze/features/social/social_repository.dart';

Map<String, dynamic> _rating(String id, String name, double score, String cls,
        String exp, double ratio, String ended, String platform) =>
    {
      'id': id,
      'campaignName': name,
      'brandName': 'GlowCo',
      'platform': platform,
      'objective': 'CONVERSIONS',
      'deliverables': {'REEL': 2, 'STORY': 3},
      'payout': 54000,
      'endedOn': ended,
      'predicted': {
        for (final m in ['reach', 'engagement', 'clicks', 'conversions'])
          m: {'low': 80, 'expected': 100, 'high': 120},
      },
      'actual': {'reach': 130, 'engagement': 100, 'clicks': 90, 'conversions': 114},
      'overallScore': score,
      'classification': cls,
      'components': {
        'campaignPerformance': 88.0,
        'reachReliability': 100.0,
        'engagementQuality': 70.0,
        'conversionPerformance': 92.0,
        'deliveryReliability': 100.0,
        'deadlineReliability': 100.0,
      },
      'expectation': exp,
      'performanceRatio': ratio,
      'verdict': 'Above expectations: 114 conversions against a predicted 80–120.',
      'partialData': false,
      'dataSource': 'campaign',
    };

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  testWidgets('performance history shows long-term score, stats and rated campaigns', (
    tester,
  ) async {
    phone(tester);
    final history = PerformanceHistory.fromJson({
      'creator': {'id': 'c1', 'displayName': 'Ayla Noor', 'niche': 'Beauty', 'location': 'Lahore'},
      'longTerm': {'campaigns': 3, 'score': 87.2, 'classification': 'Excellent', 'trend': 6.0},
      'stats': {'completedCampaigns': 3, 'onTimeRate': 1.0, 'aboveExpectationRate': 0.33},
      'ratings': [
        _rating('r1', 'Summer Glow Launch', 91, 'Excellent', 'ABOVE', 1.14, '2026-09-20', 'instagram'),
        _rating('r2', 'Monsoon Hydration', 84, 'Good', 'ON', 1.02, '2026-04-10', 'instagram'),
        _rating('r3', 'Eid Festive Luxe', 66, 'Average', 'BELOW', 0.7, '2026-02-01', 'tiktok'),
      ],
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          performanceHistoryProvider('me').overrideWith((ref) async => history),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PerformanceHistoryScreen(creatorId: 'me'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ayla Noor'), findsOneWidget);
    expect(find.text('87'), findsOneWidget);
    expect(find.text('Excellent Track Record'), findsOneWidget);
    expect(find.text('+6 pts'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget); // on-time delivery
    expect(find.text('All (3)'), findsOneWidget);
    expect(find.text('TikTok (1)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Summer Glow Launch'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Summer Glow Launch'), findsOneWidget);
    expect(find.text('Above expectation +14% conversions'), findsOneWidget);

    // Filter by platform.
    await tester.ensureVisible(find.text('TikTok (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TikTok (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Summer Glow Launch'), findsNothing);
    expect(find.text('Eid Festive Luxe'), findsOneWidget);
    expect(find.text('Below expectation -30% conversions'), findsOneWidget);

    // Score breakdown sheet.
    await tester.ensureVisible(find.text('Eid Festive Luxe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eid Festive Luxe'));
    await tester.pumpAndSettle();
    expect(find.text('Predicted vs actual'), findsOneWidget);
    expect(find.text('Score breakdown'), findsOneWidget);
  });

  testWidgets('connected profile shows fetched stats and the detected niche', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          socialProfilesProvider.overrideWith(
            (ref) async => [
              SocialProfile(
                id: 'p1',
                platform: 'youtube',
                handle: 'techwithali',
                url: 'https://www.youtube.com/@techwithali',
                dataSource: 'api',
                fetchStatus: 'ok',
                lastSynced: DateTime.now(),
                detectedNiche: 'Tech',
                latest: LatestMetrics(
                  recordedAt: DateTime.now(),
                  followers: 245000,
                  engagementRate: 0.013,
                ),
                stats: ProfileStats(
                  followers: 245000,
                  totalPosts: 412,
                  postsLast30Days: 3,
                  likesLast30Days: 8400,
                  engagementRate: 0.0134,
                ),
              ),
            ],
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const ConnectSocialsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('245K'), findsOneWidget);
    expect(find.text('Subscribers'), findsOneWidget);
    expect(find.text('8.4K'), findsOneWidget);
    expect(find.text('Likes (30d)'), findsOneWidget);
    expect(find.text('1.3%'), findsOneWidget);
    expect(find.text('412'), findsOneWidget);
    expect(find.text('Fetched from YouTube · Niche: Tech'), findsOneWidget);
  });
}
