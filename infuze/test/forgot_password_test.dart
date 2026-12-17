import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:infuze/core/api_client.dart' show ApiClient;
import 'package:infuze/core/theme/theme.dart';
import 'package:infuze/features/auth/auth_repository.dart';
import 'package:infuze/features/auth/forgot_password_screen.dart';
import 'package:infuze/features/auth/password_helpers.dart';

/// Records calls instead of talking to the API. The right code is 123456.
class _FakeRepo extends AuthRepository {
  _FakeRepo() : super(ApiClient());
  final calls = <String>[];

  @override
  Future<int> requestPasswordReset(String email) async {
    calls.add('request $email');
    return 60;
  }

  @override
  Future<void> verifyResetCode(String email, String code) async {
    calls.add('verify $code');
    if (code != '123456') {
      throw ApiException('That code is not correct. 4 attempts left.', code: 'BAD_CODE');
    }
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String password,
  }) async {
    calls.add('reset $email $code $password');
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('suggestEmail', () {
    test('fixes common domain typos', () {
      expect(suggestEmail('ayesha@gmial.com'), 'ayesha@gmail.com');
      expect(suggestEmail('ayesha@gmail.con'), 'ayesha@gmail.com');
      expect(suggestEmail('ali@hotmial.com'), 'ali@hotmail.com');
    });
    test('completes a bare domain', () {
      expect(suggestEmail('ayesha@gmail'), 'ayesha@gmail.com');
      expect(suggestEmail('ayesha@brand'), 'ayesha@brand.com');
    });
    test('leaves good or unfinished emails alone', () {
      expect(suggestEmail('ayesha@gmail.com'), isNull);
      expect(suggestEmail('ayesha@brand.pk'), isNull);
      expect(suggestEmail('ayesha@'), isNull);
      expect(suggestEmail('ayesha'), isNull);
    });
  });

  test('passwordStrength', () {
    expect(passwordStrength(''), 0);
    expect(passwordStrength('Ab1!'), 1); // too short: at most 1
    expect(passwordStrength('aaaaaaaaaaaa'), 1);
    expect(passwordStrength('Aaaaaaaaaaaa'), 2);
    expect(passwordStrength('Aaaaaaaaaaa1'), 3);
    expect(passwordStrength('AyeshaSecurity2024!'), 4);
  });

  testWidgets('request → code → new password pops with the email', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repo = _FakeRepo();
    String? popped;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  popped = await Navigator.of(context).push<String>(
                    MaterialPageRoute(
                      builder: (_) =>
                          const ForgotPasswordScreen(initialEmail: 'ayesha@gmial.com'),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Step 1: typo suggestion, then send.
    expect(find.text('Reset your password'), findsOneWidget);
    expect(find.text('Apply'), findsOneWidget);
    await tester.tap(find.text('Apply'));
    await tester.pump();
    expect(find.text('Apply'), findsNothing);
    await tester.tap(find.text('Send Reset Code'));
    await tester.pump();
    expect(repo.calls.last, 'request ayesha@gmail.com');

    // Step 2: wrong code shows the API message, right code moves on.
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('TRANSMISSION COMPLETE'), findsOneWidget);
    expect(find.text('Resend in 60s'), findsOneWidget);
    final codeField = find.widgetWithText(TextField, '6-digit code');
    await tester.enterText(codeField, '000000');
    await tester.tap(find.text('Verify Code'));
    await tester.pump();
    expect(find.text('That code is not correct. 4 attempts left.'), findsOneWidget);
    await tester.enterText(codeField, '123456');
    await tester.tap(find.text('Verify Code'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Step 3: strength meter, mismatch check, then update.
    expect(find.text('Set New Password'), findsOneWidget);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'AyeshaSecurity2024!');
    await tester.pump();
    expect(find.text('Strong password'), findsOneWidget);
    await tester.enterText(fields.at(1), 'AyeshaSecurity2024');
    await tester.pump();
    expect(find.text('Passwords do not match yet'), findsOneWidget);
    await tester.enterText(fields.at(1), 'AyeshaSecurity2024!');
    await tester.pump();
    expect(find.text('Passwords match'), findsOneWidget);
    await tester.ensureVisible(find.text('Update Password'));
    await tester.tap(find.text('Update Password'));
    await tester.pumpAndSettle();

    expect(repo.calls.last, 'reset ayesha@gmail.com 123456 AyeshaSecurity2024!');
    expect(popped, 'ayesha@gmail.com');
  });
}
