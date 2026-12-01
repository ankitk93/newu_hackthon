import 'package:dio/dio.dart';
import 'package:network_module/src/interceptors/auth_interceptor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuthInterceptor', () {
    test('adds Authorization header when token provider returns token', () {
      String? Function() provider = () => 'secret-token';
      final interceptor = AuthInterceptor(tokenProvider: provider);
      final options = RequestOptions(path: '/test');
      interceptor.onRequest(options, RequestInterceptorHandler());
      expect(options.headers['Authorization'], 'Bearer secret-token');
    });

    test('does not add header when token provider returns null', () {
      String? Function() provider = () => null;
      final interceptor = AuthInterceptor(tokenProvider: provider);
      final options = RequestOptions(path: '/test');
      interceptor.onRequest(options, RequestInterceptorHandler());
      expect(options.headers.containsKey('Authorization'), false);
    });
  });
}
