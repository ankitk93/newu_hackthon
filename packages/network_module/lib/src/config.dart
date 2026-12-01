import 'package:dio/dio.dart';

/// Logger callback for the module. App can pass a wrapper around its logger.
/// [level] e.g. 'debug', 'info', 'warning', 'error'; [tag] and [message].
typedef NetworkModuleLog = void Function(String level, String tag, String message);

/// Callback to provide auth token (e.g. from app storage). Return null if no token.
typedef NetworkModuleTokenProvider = String? Function();

/// Callback to modify request before send. Optional.
typedef NetworkModuleRequestModifier = void Function(RequestOptions options);

/// Callback to transform or inspect response. Return the same or modified response.
typedef NetworkModuleResponseTransformer = Response<dynamic> Function(Response<dynamic> response);

/// Callback when a Dio error occurs. Can convert to custom error or log.
typedef NetworkModuleErrorHandler = void Function(DioException err);

/// Configuration for the network module. Only this and the client type are part of the public API.
class NetworkModuleConfig {
  const NetworkModuleConfig({
    this.baseUrl = '',
    this.connectTimeout = const Duration(seconds: 30),
    this.receiveTimeout = const Duration(seconds: 30),
    this.sendTimeout = const Duration(seconds: 30),
    this.tokenProvider,
    this.log,
    this.requestModifier,
    this.responseTransformer,
    this.errorHandler,
    // Interceptor toggles
    this.enableConnectivity = true,
    this.enableAuth = false,
    this.enableLogging = true,
    this.enableRetry = true,
    this.enableRequestInterceptor = false,
    this.enableResponseInterceptor = false,
    this.enableCache = false,
    this.enableErrorHandling = true,
    this.enableSslPinning = false,
    // Retry
    this.maxRetries = 3,
    this.retryInitialDelay = const Duration(seconds: 1),
    // Cache
    this.cacheTtl = const Duration(minutes: 5),
    this.cacheableMethods = const ['GET'],
    this.cacheableStatusCodes = const [200],
    // SSL (optional; cert paths or bytes - app provides)
    this.sslCertPaths,
    this.sslCertBytes,
  });

  final String baseUrl;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final Duration sendTimeout;
  final NetworkModuleTokenProvider? tokenProvider;
  final NetworkModuleLog? log;
  final NetworkModuleRequestModifier? requestModifier;
  final NetworkModuleResponseTransformer? responseTransformer;
  final NetworkModuleErrorHandler? errorHandler;

  final bool enableConnectivity;
  final bool enableAuth;
  final bool enableLogging;
  final bool enableRetry;
  final bool enableRequestInterceptor;
  final bool enableResponseInterceptor;
  final bool enableCache;
  final bool enableErrorHandling;
  final bool enableSslPinning;

  final int maxRetries;
  final Duration retryInitialDelay;

  final Duration cacheTtl;
  final List<String> cacheableMethods;
  final List<int> cacheableStatusCodes;

  final List<String>? sslCertPaths;
  final List<List<int>>? sslCertBytes;
}
