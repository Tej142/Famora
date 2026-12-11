import 'package:dio/dio.dart';

import '../../models/api_exception.dart';
import '../../models/app_user.dart';
import '../api/api_client.dart';
import '../api/token_storage.dart';

class AuthResult {
  final AppUser user;
  final AuthTokens tokens;

  const AuthResult({required this.user, required this.tokens});
}

class AuthRepository {
  final ApiClient _client;

  AuthRepository(this._client);

  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {'email': email.trim(), 'password': password},
      );
      return _parseAuthResult(res.data!);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<AuthResult> signup({
    required String name,
    required String email,
    required String password,
    required String familyCode,
    required String role,
  }) async {
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        '/auth/signup',
        data: {
          'name': name.trim(),
          'email': email.trim(),
          'password': password,
          'family_code': familyCode.trim().toUpperCase(),
          'role': role,
        },
      );
      return _parseAuthResult(res.data!);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<String> requestSignupOtp({
    required String name,
    required String email,
    required String password,
    required String familyCode,
    required String role,
  }) async {
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        '/auth/signup/request-otp',
        data: {
          'name': name.trim(),
          'email': email.trim(),
          'password': password,
          'family_code': familyCode.trim().toUpperCase(),
          'role': role,
        },
      );
      return (res.data?['message'] as String?) ??
          'Verification code sent to your email.';
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<AuthResult> verifySignupOtp({
    required String email,
    required String otp,
  }) async {
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        '/auth/signup/verify-otp',
        data: {'email': email.trim(), 'otp': otp.trim()},
      );
      return _parseAuthResult(res.data!);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<String> requestSignInCode({required String email}) async {
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        '/auth/signin-code/request',
        data: {'email': email.trim()},
      );
      return (res.data?['message'] as String?) ??
          'If an account exists for this email, a sign-in code has been sent.';
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<AuthResult> verifySignInCode({
    required String email,
    required String code,
  }) async {
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        '/auth/signin-code/verify',
        data: {'email': email.trim(), 'code': code.trim()},
      );
      return _parseAuthResult(res.data!);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<String> requestPasswordReset({required String email}) async {
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        '/auth/password-reset/request',
        data: {'email': email.trim()},
      );
      return (res.data?['message'] as String?) ??
          'If an account exists for this email, a password reset link has been sent.';
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<String> confirmPasswordReset({
    required String token,
    required String newPassword,
  }) async {
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        '/auth/password-reset/confirm',
        data: {'token': token.trim(), 'new_password': newPassword},
      );
      return (res.data?['message'] as String?) ??
          'Your password has been reset.';
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<AppUser> fetchMe() async {
    try {
      final res = await _client.dio.get<Map<String, dynamic>>('/auth/me');
      return AppUser.fromJson(res.data!['user'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<AppUser> updateProfile({
    String? name,
    String? role,
    String? currentPassword,
    String? newPassword,
  }) async {
    try {
      final payload = <String, dynamic>{};
      if (name != null) payload['name'] = name.trim();
      if (role != null) payload['role'] = role;
      if (newPassword != null && newPassword.isNotEmpty) {
        payload['current_password'] = currentPassword ?? '';
        payload['new_password'] = newPassword;
      }
      final res = await _client.dio.patch<Map<String, dynamic>>(
        '/auth/me',
        data: payload,
      );
      return AppUser.fromJson(res.data!['user'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<void> logout(String? refreshToken) async {
    try {
      await _client.dio.post<void>(
        '/auth/logout',
        data: refreshToken != null ? {'refresh_token': refreshToken} : const {},
      );
    } on DioException {
      // Local sign-out still succeeds if network call fails.
    }
  }

  Future<void> deleteMyAccount({String? password}) async {
    try {
      await _client.dio.delete<void>(
        '/auth/me',
        data: password != null && password.isNotEmpty
            ? {'password': password}
            : null,
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  AuthResult _parseAuthResult(Map<String, dynamic> data) {
    final user = AppUser.fromJson(data['user'] as Map<String, dynamic>);
    final tokens = AuthTokens(
      accessToken: data['access_token'] as String,
      refreshToken: data['refresh_token'] as String,
    );
    return AuthResult(user: user, tokens: tokens);
  }
}
