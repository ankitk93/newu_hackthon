import 'package:dio/dio.dart';

import 'config.dart';
import 'interceptors/auth_interceptor.dart';
import 'interceptors/cache_interceptor.dart';
import 'interceptors/connectivity_interceptor.dart';
import 'interceptors/error_handling_interceptor.dart';
import 'interceptors/logging_interceptor.dart';
import 'interceptors/request_interceptor.dart';
import 'interceptors/response_interceptor.dart';
import 'interceptors/retry_interceptor.dart';

/// HTTP client built from [NetworkModuleConfig]. Exposed by the module's public API.
class DioClient {
  DioClient(this._config) {
    _dio = Dio(
      BaseOptions(
        baseUrl: _config.baseUrl,
        connectTimeout: _config.connectTimeout,
        receiveTimeout: _config.receiveTimeout,
        sendTimeout: _config.sendTimeout,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    _dio.interceptors.addAll(_buildInterceptors());
  }

  final NetworkModuleConfig _config;
  late final Dio _dio;

  Dio get dio => _dio;

  List<Interceptor> _buildInterceptors() {
    final list = <Interceptor>[];

    if (_config.enableConnectivity) {
      list.add(ConnectivityInterceptor(log: _config.log));
    }
    if (_config.enableAuth && _config.tokenProvider != null) {
      list.add(AuthInterceptor(tokenProvider: _config.tokenProvider!));
    }
    if (_config.enableLogging) {
      list.add(LoggingInterceptor(log: _config.log));
    }
    if (_config.enableRetry) {
      list.add(RetryInterceptor(dio: _dio, config: _config));
    }
    if (_config.enableRequestInterceptor && _config.requestModifier != null) {
      list.add(RequestInterceptor(modifier: _config.requestModifier!));
    }
    if (_config.enableResponseInterceptor && _config.responseTransformer != null) {
      list.add(ResponseInterceptor(transformer: _config.responseTransformer!));
    }
    if (_config.enableCache) {
      list.add(CacheInterceptor(config: _config));
    }
    if (_config.enableErrorHandling) {
      list.add(ErrorHandlingInterceptor(errorHandler: _config.errorHandler));
    }

    return list;
  }

  void updateBaseUrl(String baseUrl) {
    _dio.options.baseUrl = baseUrl;
  }

  void setAuthToken(String token) {
    _dio.options.headers['Authorization'] = 'Bearer $token';
  }

  void clearAuthToken() {
    _dio.options.headers.remove('Authorization');
  }

  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) =>
      _dio.get<T>(path, queryParameters: queryParameters, options: options);

  Future<Response<T>> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) =>
      _dio.post<T>(path, data: data, queryParameters: queryParameters, options: options);

  Future<Response<T>> put<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) =>
      _dio.put<T>(path, data: data, queryParameters: queryParameters, options: options);

  Future<Response<T>> delete<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) =>
      _dio.delete<T>(path, data: data, queryParameters: queryParameters, options: options);
}
