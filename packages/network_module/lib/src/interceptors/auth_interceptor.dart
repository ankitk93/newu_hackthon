import 'package:dio/dio.dart';

import '../config.dart';

/// Adds Authorization header from config token provider.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({required NetworkModuleTokenProvider tokenProvider})
      : _tokenProvider = tokenProvider;

  final NetworkModuleTokenProvider _tokenProvider;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = _tokenProvider();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    return handler.next(options);
  }
}
