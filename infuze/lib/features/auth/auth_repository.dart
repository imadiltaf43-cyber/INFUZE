import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';

export '../../core/api_client.dart' show ApiException, apiClientProvider;

class AuthUser {
  AuthUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    this.hasPassword = true,
    this.passwordChangedAt,
  });
  final String id;
  final String email;
  final String
  fullName; // may be empty for creators until they fill their profile
  final String role; // 'business' or 'creator'

  /// False for Google-only accounts (no password to change).
  final bool hasPassword;

  /// When the password was last changed or reset (null = never since sign-up).
  final DateTime? passwordChangedAt;

  bool get isBusiness => role == 'business';

  AuthUser copyWith({String? fullName}) => AuthUser(
    id: id,
    email: email,
    fullName: fullName ?? this.fullName,
    role: role,
    hasPassword: hasPassword,
    passwordChangedAt: passwordChangedAt,
  );

  factory AuthUser.fromJson(Map<String, dynamic> j) => AuthUser(
    id: j['id'] as String,
    email: j['email'] as String,
    fullName: (j['fullName'] as String?) ?? '',
    role: j['role'] as String,
    hasPassword: (j['hasPassword'] as bool?) ?? true,
    passwordChangedAt: j['passwordChangedAt'] == null
        ? null
        : DateTime.tryParse(j['passwordChangedAt'] as String),
  );
}

class AuthRepository {
  AuthRepository(this._api);
  final ApiClient _api;

  Future<AuthUser> _signIn(
    String path,
    Map<String, dynamic> body, {
    bool put = false,
  }) async {
    final data = put ? await _api.put(path, body) : await _api.post(path, body);
    await _api.saveToken(data['token'] as String);
    return AuthUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  /// Business: pass [fullName] (organization name). Creator: leave it null.
  Future<AuthUser> register({
    String? fullName,
    required String email,
    required String password,
    required String role,
  }) {
    return _signIn('/auth/register', {
      if (fullName != null && fullName.isNotEmpty) 'fullName': fullName,
      'email': email,
      'password': password,
      'role': role,
    });
  }

  Future<AuthUser> login({required String email, required String password}) {
    return _signIn('/auth/login', {'email': email, 'password': password});
  }

  /// [mode] is 'signup' or 'signin'. [role] is needed for 'signup'.
  Future<AuthUser> googleAuth({
    required String idToken,
    required String mode,
    String? role,
  }) {
    return _signIn('/auth/google', {
      'idToken': idToken,
      'mode': mode,
      'role': ?role,
    });
  }

  // ---- Account recovery (SFR-003): email → 6-digit code → new password ----

  /// Emails a reset code. Returns the resend cooldown in seconds.
  Future<int> requestPasswordReset(String email) async {
    final data = await _api.post('/auth/forgot-password', {'email': email});
    return (data['resendAfterSeconds'] as num?)?.toInt() ?? 60;
  }

  /// Throws [ApiException] (BAD_CODE / CODE_EXPIRED) when the code is wrong.
  Future<void> verifyResetCode(String email, String code) =>
      _api.post('/auth/verify-reset-code', {'email': email, 'code': code});

  /// Sets the new password. Every other session is signed out by the server.
  Future<void> resetPassword({
    required String email,
    required String code,
    required String password,
  }) => _api.post('/auth/reset-password', {
    'email': email,
    'code': code,
    'password': password,
  });

  /// Changes the password of the signed-in user and keeps this session signed in
  /// (the server returns a new token; other devices are signed out).
  Future<AuthUser> changePassword({
    required String currentPassword,
    required String newPassword,
  }) {
    return _signIn('/auth/password', {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    }, put: true);
  }

  /// The signed-in user for the saved token, or null if there is no valid token.
  Future<AuthUser?> currentUser() async {
    if (await _api.readToken() == null) return null;
    try {
      final data = await _api.get('/auth/me');
      return AuthUser.fromJson(data['user'] as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.status == 401 || e.status == 404) {
        await _api.clearToken();
        return null;
      }
      rethrow;
    }
  }

  Future<void> logout() => _api.clearToken();
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.read(apiClientProvider)),
);
