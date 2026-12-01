import 'package:dio/dio.dart';

import '../config.dart';

/// Invokes config error handler for Dio errors; then passes to next.
class ErrorHandlingInterceptor extends Interceptor {
  ErrorHandlingInterceptor({NetworkModuleErrorHandler? errorHandler}) : _errorHandler = errorHandler;

  final NetworkModuleErrorHandler? _errorHandler;

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _errorHandler?.call(err);
    return handler.next(err);
  }
}
