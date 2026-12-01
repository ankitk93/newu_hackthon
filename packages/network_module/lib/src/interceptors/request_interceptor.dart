import 'package:dio/dio.dart';

import '../config.dart';

/// Applies optional request modification from config (e.g. custom headers).
class RequestInterceptor extends Interceptor {
  RequestInterceptor({required NetworkModuleRequestModifier modifier}) : _modifier = modifier;

  final NetworkModuleRequestModifier _modifier;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    _modifier(options);
    return handler.next(options);
  }
}
