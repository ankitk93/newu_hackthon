import 'package:dio/dio.dart';

import '../config.dart';

/// Applies optional response transformation from config.
class ResponseInterceptor extends Interceptor {
  ResponseInterceptor({required NetworkModuleResponseTransformer transformer})
      : _transformer = transformer;

  final NetworkModuleResponseTransformer _transformer;

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    final transformed = _transformer(response);
    return handler.next(transformed);
  }
}
