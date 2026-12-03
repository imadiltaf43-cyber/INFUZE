import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_repository.dart';

/// Who is signed in. `null` = signed out. Restores the session from the saved
/// token on app start, and logs out automatically when the API returns 401.
class SessionController extends AsyncNotifier<AuthUser?> {
  @override
  Future<AuthUser?> build() async {
    ref.read(apiClientProvider).onUnauthorized = () {
      if (state.value != null) logout();
    };
    return ref.read(authRepositoryProvider).currentUser();
  }

  void signedIn(AuthUser user) => state = AsyncData(user);

  /// Updates the cached name after a profile edit.
  void nameChanged(String fullName) {
    final u = state.value;
    if (u == null) return;
    state = AsyncData(
      AuthUser(id: u.id, email: u.email, fullName: fullName, role: u.role),
    );
  }

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    state = const AsyncData(null);
  }

  /// Retry after a failed start-up check (e.g. server unreachable).
  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(authRepositoryProvider).currentUser(),
    );
  }
}

final sessionProvider = AsyncNotifierProvider<SessionController, AuthUser?>(
  SessionController.new,
);
