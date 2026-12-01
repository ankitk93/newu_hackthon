import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';

import '../config.dart';

/// Fails the request when device has no internet connectivity.
class ConnectivityInterceptor extends Interceptor {
  ConnectivityInterceptor({NetworkModuleLog? log})
      : _connectivity = Connectivity(),
        _log = log;

  final Connectivity _connectivity;
  final NetworkModuleLog? _log;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final result = await _connectivity.checkConnectivity();
    if (result.contains(ConnectivityResult.none)) {
      _log?.call('warning', 'ConnectivityInterceptor', 'No internet connection');
      return handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          message: 'No internet connection. Please check your network settings.',
        ),
      );
    }
    return handler.next(options);
  }
}
