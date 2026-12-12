import 'package:dio/dio.dart';

import '../../core/constants.dart';
import 'http_adapter_stub.dart' if (dart.library.js_interop) 'http_adapter_web.dart';
import 'token_storage.dart';

/// Shared Dio client that attaches bearer tokens (native) or uses browser
/// `HttpOnly` cookies (web) and refreshes expired access tokens transparently
/// using a single-flight lock.
class ApiClient {
  final Dio dio;
  final Dio _refreshDio;
  final TokenStorage tokenStorage;
  final void Function()? onSessionExpired;

  Future<String?>? _refreshInFlight;

  ApiClient({
    required this.tokenStorage,
    this.onSessionExpired,
    String? baseUrl,
  })  : dio = Dio(
          BaseOptions(
            baseUrl: '${baseUrl ?? AppConstants.apiBaseUrl}${AppConstants.apiPrefix}',
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 60),
            headers: const {'Content-Type': 'application/json'},
          ),
        ),
        _refreshDio = Dio(
          BaseOptions(
            baseUrl: '${baseUrl ?? AppConstants.apiBaseUrl}${AppConstants.apiPrefix}',
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 60),
            headers: const {'Content-Type': 'application/json'},
          ),
        ) {
    if (tokenStorage.usesHttpOnlyCookies) {
      configureWebCredentials(dio);
      configureWebCredentials(_refreshDio);
    }
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: _onRequest,
        onError: _onError,
      ),
    );
  }

  static bool _isAuthPublicEndpoint(String path) {
    return path.startsWith('/auth/') && path != '/auth/me';
  }

  Future<void> _onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!tokenStorage.usesHttpOnlyCookies &&
        !_isAuthPublicEndpoint(options.path)) {
      final tokens = await tokenStorage.readTokens();
      if (tokens != null) {
        options.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
      }
    }
    handler.next(options);
  }

  Future<void> _onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final status = err.response?.statusCode;
    final options = err.requestOptions;
    final alreadyRetried = options.extra['_retried'] == true;

    if (status == 401 &&
        !alreadyRetried &&
        !_isAuthPublicEndpoint(options.path)) {
      final newAccess = await _refreshAccessToken();
      if (newAccess != null) {
        options.extra['_retried'] = true;
        if (!tokenStorage.usesHttpOnlyCookies) {
          options.headers['Authorization'] = 'Bearer $newAccess';
        }
        try {
          final response = await dio.fetch<dynamic>(options);
          handler.resolve(response);
          return;
        } on DioException catch (retryErr) {
          handler.next(retryErr);
          return;
        }
      }
    }

    handler.next(err);
  }

  Future<String?> _refreshAccessToken() {
    _refreshInFlight ??= _performRefresh().whenComplete(() {
      _refreshInFlight = null;
    });
    return _refreshInFlight!;
  }

  Future<String?> _performRefresh() async {
    if (tokenStorage.usesHttpOnlyCookies) {
      try {
        await _refreshDio.post<Map<String, dynamic>>(
          '/auth/refresh',
          data: const <String, dynamic>{},
        );
        return 'cookie';
      } on DioException {
        onSessionExpired?.call();
        return null;
      }
    }

    final current = await tokenStorage.readTokens();
    if (current == null) {
      onSessionExpired?.call();
      return null;
    }

    try {
      final response = await _refreshDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refresh_token': current.refreshToken},
      );
      final body = response.data;
      final access = body?['access_token'] as String?;
      final refresh = body?['refresh_token'] as String?;
      if (access == null || refresh == null) {
        await tokenStorage.clearTokens();
        onSessionExpired?.call();
        return null;
      }

      await tokenStorage.saveTokens(
        AuthTokens(accessToken: access, refreshToken: refresh),
      );
      return access;
    } on DioException {
      await tokenStorage.clearTokens();
      onSessionExpired?.call();
      return null;
    }
  }
}
