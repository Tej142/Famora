import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../../data/api/token_storage.dart';
import '../../data/repositories/auth_repository.dart';
import '../../models/api_exception.dart';
import '../../models/app_user.dart';

enum AuthStatus {
  initializing,
  unauthenticated,
  pending,
  active,
  superAdmin,
}

class AuthState {
  final AuthStatus status;
  final AppUser? user;
  final bool isBusy;
  final String? errorMessage;

  const AuthState({
    required this.status,
    this.user,
    this.isBusy = false,
    this.errorMessage,
  });

  const AuthState.initializing()
      : status = AuthStatus.initializing,
        user = null,
        isBusy = false,
        errorMessage = null;

  const AuthState.unauthenticated({this.errorMessage})
      : status = AuthStatus.unauthenticated,
        user = null,
        isBusy = false;

  factory AuthState.fromUser(AppUser user) {
    final AuthStatus status;
    if (user.isPending) {
      status = AuthStatus.pending;
    } else if (user.isSuperAdmin) {
      status = AuthStatus.superAdmin;
    } else if (user.isActive) {
      status = AuthStatus.active;
    } else {
      status = AuthStatus.unauthenticated;
    }
    return AuthState(status: status, user: user);
  }

  AuthState copyWith({
    AuthStatus? status,
    AppUser? user,
    bool? isBusy,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final tokenStorageProvider = Provider<TokenStorage>((ref) {
  if (kIsWeb) return const CookieTokenStorage();
  return SecureTokenStorage();
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(tokenStorageProvider);
  return ApiClient(
    tokenStorage: storage,
    onSessionExpired: () {
      ref.read(authProvider.notifier).handleSessionExpired();
    },
  );
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(apiClientProvider));
});

final authProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

class AuthController extends Notifier<AuthState> {
  bool _initialized = false;

  @override
  AuthState build() {
    if (!_initialized) {
      _initialized = true;
      Future.microtask(restoreSession);
    }
    return const AuthState.initializing();
  }

  TokenStorage get _storage => ref.read(tokenStorageProvider);
  AuthRepository get _repo => ref.read(authRepositoryProvider);

  Future<void> restoreSession() async {
    try {
      if (!_storage.usesHttpOnlyCookies) {
        final tokens = await _storage.readTokens();
        if (tokens == null) {
          state = const AuthState.unauthenticated();
          return;
        }
      }
      final user = await _repo.fetchMe();
      state = AuthState.fromUser(user);
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        await _storage.clearTokens();
      }
      state = const AuthState.unauthenticated();
    } catch (_) {
      state = const AuthState.unauthenticated();
    }
  }

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final result = await _repo.login(email: email, password: password);
      await _storage.saveTokens(result.tokens);
      state = AuthState.fromUser(result.user);
      return true;
    } on ApiException catch (e) {
      state = AuthState.unauthenticated(errorMessage: e.message);
      return false;
    }
  }

  Future<bool> signUp({
    required String name,
    required String email,
    required String password,
    required String familyCode,
    required String role,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final result = await _repo.signup(
        name: name,
        email: email,
        password: password,
        familyCode: familyCode,
        role: role,
      );
      await _storage.saveTokens(result.tokens);
      state = AuthState.fromUser(result.user);
      return true;
    } on ApiException catch (e) {
      state = AuthState.unauthenticated(errorMessage: e.message);
      return false;
    }
  }

  Future<String?> requestSignupOtp({
    required String name,
    required String email,
    required String password,
    required String familyCode,
    required String role,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final msg = await _repo.requestSignupOtp(
        name: name,
        email: email,
        password: password,
        familyCode: familyCode,
        role: role,
      );
      state = const AuthState.unauthenticated();
      return msg;
    } on ApiException catch (e) {
      state = AuthState.unauthenticated(errorMessage: e.message);
      return null;
    }
  }

  Future<bool> verifySignupOtp({
    required String email,
    required String otp,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final result = await _repo.verifySignupOtp(email: email, otp: otp);
      await _storage.saveTokens(result.tokens);
      state = AuthState.fromUser(result.user);
      return true;
    } on ApiException catch (e) {
      state = AuthState.unauthenticated(errorMessage: e.message);
      return false;
    }
  }

  Future<String?> requestSignInCode({required String email}) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final msg = await _repo.requestSignInCode(email: email);
      state = const AuthState.unauthenticated();
      return msg;
    } on ApiException catch (e) {
      state = AuthState.unauthenticated(errorMessage: e.message);
      return null;
    }
  }

  Future<bool> verifySignInCode({
    required String email,
    required String code,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final result = await _repo.verifySignInCode(email: email, code: code);
      await _storage.saveTokens(result.tokens);
      state = AuthState.fromUser(result.user);
      return true;
    } on ApiException catch (e) {
      state = AuthState.unauthenticated(errorMessage: e.message);
      return false;
    }
  }

  Future<String?> requestPasswordReset({required String email}) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final msg = await _repo.requestPasswordReset(email: email);
      state = state.copyWith(isBusy: false, clearError: true);
      return msg;
    } on ApiException catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.message);
      return null;
    }
  }

  Future<String?> confirmPasswordReset({
    required String token,
    required String newPassword,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final msg = await _repo.confirmPasswordReset(
        token: token,
        newPassword: newPassword,
      );
      state = state.copyWith(isBusy: false, clearError: true);
      return msg;
    } on ApiException catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.message);
      return null;
    }
  }

  Future<void> refreshMe() async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final user = await _repo.fetchMe();
      state = AuthState.fromUser(user);
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        await _storage.clearTokens();
        state = AuthState.unauthenticated(errorMessage: e.message);
      } else {
        state = state.copyWith(isBusy: false, errorMessage: e.message);
      }
    }
  }

  /// Silently refreshes the signed-in user's profile/permissions without
  /// triggering loading indicators or route transitions unless user data changed.
  Future<void> syncUserSilently() async {
    final current = state.user;
    if (current == null) return;
    try {
      final fresh = await _repo.fetchMe();
      final changed = fresh.id != current.id ||
          fresh.familyId != current.familyId ||
          fresh.familyName != current.familyName ||
          fresh.name != current.name ||
          fresh.email != current.email ||
          fresh.roleLabel != current.roleLabel ||
          fresh.accessLevel != current.accessLevel ||
          fresh.canClear != current.canClear ||
          fresh.status != current.status;
      if (changed) {
        state = AuthState.fromUser(fresh);
      }
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        await _storage.clearTokens();
        state = AuthState.unauthenticated(errorMessage: e.message);
      }
    } catch (_) {
      // Ignore transient offline/test errors during background tab sync.
    }
  }

  Future<void> signOut() async {
    final tokens = await _storage.readTokens();
    await _repo.logout(tokens?.refreshToken);
    await _storage.clearTokens();
    state = const AuthState.unauthenticated();
  }

  Future<bool> updateProfile({
    String? name,
    String? role,
    String? currentPassword,
    String? newPassword,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final updated = await _repo.updateProfile(
        name: name,
        role: role,
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      state = AuthState.fromUser(updated);
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.message);
      return false;
    }
  }

  Future<bool> deleteMyAccount({String? password}) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await _repo.deleteMyAccount(password: password);
      await _storage.clearTokens();
      state = const AuthState.unauthenticated();
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.message);
      return false;
    }
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(clearError: true);
    }
  }

  void handleSessionExpired() {
    if (state.status != AuthStatus.unauthenticated &&
        state.status != AuthStatus.initializing) {
      state = const AuthState.unauthenticated(
        errorMessage: 'Your session expired. Please sign in again.',
      );
    }
  }
}

/// Bridges Riverpod auth updates into GoRouter's `refreshListenable`.
class AuthRouterNotifier extends ChangeNotifier {
  AuthRouterNotifier(Ref ref) {
    ref.listen<AuthState>(authProvider, (_, _) => notifyListeners());
  }
}

final authRouterNotifierProvider = Provider<AuthRouterNotifier>((ref) {
  final notifier = AuthRouterNotifier(ref);
  ref.onDispose(notifier.dispose);
  return notifier;
});
