import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:infuze/core/theme/theme.dart';
import 'package:infuze/features/social/connect_socials_screen.dart';
import 'package:infuze/features/social/social_repository.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('shows connected, data-needed and not-connected platform cards', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          socialProfilesProvider.overrideWith(
            (ref) async => [
              SocialProfile(
                id: 'p1',
                platform: 'instagram',
                handle: 'zainab.creates',
                url: 'https://instagram.com/zainab.creates',
                dataSource: 'manual',
                lastSynced: DateTime.now().subtract(
                  const Duration(minutes: 12),
                ),
                latest: LatestMetrics(
                  recordedAt: DateTime.now(),
                  followers: 120000,
                  engagementRate: 0.054,
                ),
              ),
              SocialProfile(
                id: 'p2',
                platform: 'tiktok',
                handle: 'zainab',
                url: 'https://www.tiktok.com/@zainab',
                dataSource: 'manual',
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

    expect(find.text('Connect Your Social Profiles'), findsOneWidget);
    // Instagram: connected with data.
    expect(find.text('@zainab.creates'), findsOneWidget);
    expect(find.text('120K'), findsOneWidget);
    expect(find.text('5.4%'), findsOneWidget);
    expect(find.text('SYNCED 12M AGO'), findsOneWidget);
    // TikTok: linked, analytics still needed.
    expect(find.text('DATA NEEDED'), findsOneWidget);
    expect(find.text('Upload My Analytics'), findsOneWidget);
    // YouTube: not connected yet.
    expect(find.text('Paste your YouTube profile URL'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
    expect(find.text('1 of 3 connected'), findsOneWidget);
  });
}
