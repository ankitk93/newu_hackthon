import 'package:dio/dio.dart';

import '../config.dart';

/// Retries failed requests with configurable backoff (timeouts and 5xx).
class RetryInterceptor extends Interceptor {
  RetryInterceptor({required Dio dio, required NetworkModuleConfig config})
      : _dio = dio,
        _config = config;

  final Dio _dio;
  final NetworkModuleConfig _config;

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (!_shouldRetry(err)) {
      return handler.next(err);
    }
    final retryCount = err.requestOptions.extra['retryCount'] as int? ?? 0;
    if (retryCount >= _config.maxRetries) {
      _config.log?.call(
        'error',
        'RetryInterceptor',
        'Request failed after ${_config.maxRetries} retries: ${err.requestOptions.path}',
      );
      return handler.next(err);
    }
    final delay = _config.retryInitialDelay * (retryCount + 1);
    _config.log?.call(
      'warning',
      'RetryInterceptor',
      'Retrying (${retryCount + 1}/${_config.maxRetries}) after ${delay.inSeconds}s: ${err.requestOptions.path}',
    );
    await Future<void>.delayed(delay);
    err.requestOptions.extra['retryCount'] = retryCount + 1;
    try {
      final response = await _dio.fetch(err.requestOptions);
      return handler.resolve(response);
    } on DioException catch (e) {
      return handler.next(e);
    }
  }

  bool _shouldRetry(DioException err) {
    return err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.sendTimeout ||
        (err.response?.statusCode != null && err.response!.statusCode! >= 500);
  }
}
