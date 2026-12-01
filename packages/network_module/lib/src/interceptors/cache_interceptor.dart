import 'package:dio/dio.dart';

import '../config.dart';

/// In-memory response cache by method+URL with TTL. Serves from cache on request, stores on response.
class CacheInterceptor extends Interceptor {
  CacheInterceptor({required NetworkModuleConfig config}) : _config = config;

  final NetworkModuleConfig _config;
  final Map<String, _CacheEntry> _cache = {};

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!_config.cacheableMethods.contains(options.method)) {
      return handler.next(options);
    }
    final key = _cacheKey(options);
    final entry = _cache[key];
    if (entry != null && !entry.isExpired(_config.cacheTtl)) {
      return handler.resolve(
        entry.response,
        true,
      );
    }
    return handler.next(options);
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    if (!_config.cacheableMethods.contains(response.requestOptions.method) ||
        !_config.cacheableStatusCodes.contains(response.statusCode)) {
      return handler.next(response);
    }
    final key = _cacheKey(response.requestOptions);
    _cache[key] = _CacheEntry(response, DateTime.now());
    return handler.next(response);
  }

  String _cacheKey(RequestOptions options) {
    return '${options.method}:${options.uri.toString()}';
  }
}

class _CacheEntry {
  _CacheEntry(this.response, this.storedAt);
  final Response<dynamic> response;
  final DateTime storedAt;

  bool isExpired(Duration ttl) => DateTime.now().difference(storedAt) > ttl;
}
