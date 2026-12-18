import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:infuze/core/api_client.dart' show ApiClient;
import 'package:infuze/core/theme/theme.dart';
import 'package:infuze/features/auth/auth_repository.dart';
import 'package:infuze/features/profile/change_password_sheet.dart';

AuthUser _user({bool hasPassword = true, DateTime? changed}) => AuthUser(
  id: 'u1',
  email: 'ayesha@glowco.pk',
  fullName: 'GlowCo',
  role: 'business',
  hasPassword: hasPassword,
  passwordChangedAt: changed,
);

/// The right current password is "old-password-123".
class _FakeRepo extends AuthRepository {
  _FakeRepo() : super(ApiClient());
  final calls = <String>[];

  @override
  Future<AuthUser> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    calls.add('$currentPassword -> $newPassword');
    if (currentPassword != 'old-password-123') {
      throw ApiException(
        'Your current password is not correct.',
        code: 'WRONG_PASSWORD',
      );
    }
    return _user(changed: DateTime.now());
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('passwordUpdatedLabel', () {
    final now = DateTime(2026, 12, 18, 12);
    expect(passwordUpdatedLabel(_user(), now: now), 'Update your sign-in password');
    expect(passwordUpdatedLabel(_user(hasPassword: false), now: now), 'You sign in with Google');
    expect(
      passwordUpdatedLabel(_user(changed: DateTime(2026, 12, 18, 9)), now: now),
      'Last updated today',
    );
    expect(
      passwordUpdatedLabel(_user(changed: DateTime(2026, 11, 6, 12)), now: now),
      'Last updated 42 days ago',
    );
  });

  testWidgets('wrong current password shows the error; right one closes the sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repo = _FakeRepo();
    bool? result;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async =>
                    result = await showChangePasswordSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Change Password'), findsOneWidget);
    expect(find.text('Password Strength'), findsOneWidget);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'wrong-password');
    await tester.enterText(fields.at(1), 'GlowCorp\$2025*Lahore');
    await tester.pump();
    expect(find.text('Password Strength: Strong'), findsOneWidget);
    await tester.enterText(fields.at(2), 'GlowCorp\$2025*Lahore');
    await tester.pump();
    expect(find.text('Passwords match'), findsOneWidget);

    await tester.tap(find.text('Update Password'));
    await tester.pump();
    expect(find.text('Your current password is not correct.'), findsOneWidget);
    expect(result, isNull);

    await tester.enterText(fields.at(0), 'old-password-123');
    await tester.tap(find.text('Update Password'));
    await tester.pumpAndSettle();
    expect(repo.calls.last, 'old-password-123 -> GlowCorp\$2025*Lahore');
    expect(result, isTrue);
  });
}
