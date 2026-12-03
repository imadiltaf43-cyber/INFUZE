import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// Android emulator reaches your PC at 10.0.2.2.
// Use http://localhost:3000 for Windows/Chrome, or your PC's Wi-Fi IP for a real phone.
const String kBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:3000',
);

/// All API routes live under this prefix.
const String kApiPrefix = '/api/v1';

/// Error from the API ({ error: { code, message } }) or from the network.
class ApiException implements Exception {
  ApiException(this.message, {this.code, this.status});
  final String message;
  final String? code;
  final int? status;
  @override
  String toString() => message;
}

ApiException _toApiException(DioException e) {
  final data = e.response?.data;
  if (data is Map && data['error'] is Map) {
    final err = data['error'] as Map;
    return ApiException(
      err['message'].toString(),
      code: err['code']?.toString(),
      status: e.response?.statusCode,
    );
  }
  if (e.type == DioExceptionType.receiveTimeout) {
    return ApiException('The server took too long to answer. Try again.');
  }
  return ApiException(
    'Cannot reach the server at $kBaseUrl. Check that the backend is running '
    'and that this phone is on the same Wi-Fi as the PC.',
  );
}

/// The one HTTP client of the app. Adds the saved token to every request and
/// reports 401 responses through [onUnauthorized] (the session logs out).
class ApiClient {
  ApiClient()
    : dio = Dio(
        BaseOptions(
          baseUrl: '$kBaseUrl$kApiPrefix',
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 60),
        ),
      ) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _storage.read(key: 'token');
          if (token != null) options.headers['Authorization'] = 'Bearer $token';
          handler.next(options);
        },
        onError: (e, handler) {
          if (e.response?.statusCode == 401 &&
              !e.requestOptions.path.startsWith('/auth/')) {
            onUnauthorized?.call();
          }
          handler.next(e);
        },
      ),
    );
  }

  final Dio dio;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  /// Set by the session controller.
  void Function()? onUnauthorized;

  Future<String?> readToken() => _storage.read(key: 'token');
  Future<void> saveToken(String token) =>
      _storage.write(key: 'token', value: token);
  Future<void> clearToken() => _storage.delete(key: 'token');

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
  }) => _send(() => dio.get(path, queryParameters: query));

  Future<Map<String, dynamic>> post(String path, [Object? body]) =>
      _send(() => dio.post(path, data: body));

  Future<Map<String, dynamic>> put(String path, [Object? body]) =>
      _send(() => dio.put(path, data: body));

  Future<Map<String, dynamic>> delete(String path) =>
      _send(() => dio.delete(path));

  Future<Map<String, dynamic>> _send(
    Future<Response<dynamic>> Function() call,
  ) async {
    try {
      final res = await call();
      final data = res.data;
      return data is Map<String, dynamic> ? data : <String, dynamic>{};
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }
}

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());
