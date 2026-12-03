import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:infuze/core/theme/theme.dart';
import 'package:infuze/features/auth/auth_screen.dart';

Future<void> _pump(WidgetTester tester, {bool signIn = false}) async {
  tester.view.physicalSize = const Size(1170, 2532); // phone, 3x
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light,
        home: AuthScreen(startOnSignIn: signIn),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  // No network in tests: fall back to the default font.
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('create mode matches 01b and shows Confirm Password', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('CONFIRM PASSWORD'), findsOneWidget);
    expect(find.text('Continue to Brand Campaign Setup'), findsOneWidget);
  });

  testWidgets('choosing Creator changes the CTA and hides the name field', (
    tester,
  ) async {
    await _pump(tester);
    await tester.ensureVisible(find.text('Creator / Influencer'));
    await tester.tap(find.text('Creator / Influencer'));
    await tester.pump();
    expect(
      find.text('Continue to Creator Profile Verification'),
      findsOneWidget,
    );
    expect(find.text('FULL NAME OR ORGANIZATION'), findsNothing);
  });

  testWidgets('mismatched passwords show an error on the label row', (
    tester,
  ) async {
    await _pump(tester);
    final fields = find.byType(TextField);
    // name, email, password, confirm
    await tester.enterText(fields.at(2), 'abcdefghijkl');
    await tester.enterText(fields.at(3), 'something-else');
    await tester.pump();
    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  testWidgets('sign-in mode hides Confirm Password and role cards', (
    tester,
  ) async {
    await _pump(tester, signIn: true);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('CONFIRM PASSWORD'), findsNothing);
    expect(find.text('Business / Brand'), findsNothing);
  });
}
