import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'auth_repository.dart';

/// The WEB client ID from Google Cloud Console (type: Web application).
/// Paste it below, or pass it when running:
///   flutter run --dart-define=GOOGLE_WEB_CLIENT_ID=xxxx.apps.googleusercontent.com
const String kGoogleWebClientId = String.fromEnvironment(
  'GOOGLE_WEB_CLIENT_ID',
  defaultValue: '275919473032-m3majc4rk1hn97rq5la500vqhd50504e.apps.googleusercontent.com',
);

class GoogleAuthService {
  static bool _initialized = false;

  /// Opens the Google account picker and returns a Google ID token.
  Future<String> getIdToken() async {
    try {
      if (!_initialized) {
        await GoogleSignIn.instance.initialize(
          serverClientId: kGoogleWebClientId,
        );
        _initialized = true;
      }
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw ApiException('Google did not return an ID token. Try again.');
      }
      return idToken;
    } on GoogleSignInException catch (e) {
      if (e.code.name == 'canceled') {
        throw ApiException('Google sign-in was cancelled.');
      }
      throw ApiException(
        'Google sign-in failed (${e.code.name}). Check the setup steps.',
      );
    }
  }
}

final googleAuthServiceProvider = Provider<GoogleAuthService>(
  (ref) => GoogleAuthService(),
);
