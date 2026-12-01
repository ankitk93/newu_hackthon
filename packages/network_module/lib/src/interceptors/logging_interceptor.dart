import 'package:dio/dio.dart';

import '../config.dart';

/// Logs request and response using config logger.
class LoggingInterceptor extends Interceptor {
  LoggingInterceptor({NetworkModuleLog? log, this.responseOnly = false}) : _log = log;

  final NetworkModuleLog? _log;
  final bool responseOnly;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!responseOnly) {
      _log?.call(
        'debug',
        'HTTP',
        '→ ${options.method} ${options.baseUrl}${options.path}',
      );
    }
    return handler.next(options);
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    _log?.call(
      'debug',
      'HTTP',
      '← ${response.statusCode} ${response.requestOptions.method} ${response.requestOptions.path}',
    );
    return handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _log?.call(
      'error',
      'HTTP',
      '✗ ${err.response?.statusCode ?? "unknown"} ${err.requestOptions.method} ${err.requestOptions.path}',
    );
    return handler.next(err);
  }
}
