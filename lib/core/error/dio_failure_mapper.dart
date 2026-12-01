import 'package:dio/dio.dart';

import 'failures.dart';

/// Maps [DioException] from the network layer to app-level [Failure].
/// Use this in repositories/datasources so all API errors are handled consistently.
///
/// Retry (timeouts, 5xx) is handled by [RetryInterceptor] before the error
/// reaches the repository; by the time we map here, retries are already exhausted
/// or the error was not retriable (e.g. 4xx, no connection).
Failure mapDioExceptionToFailure(DioException err) {
  final statusCode = err.response?.statusCode;
  final message = _extractMessage(err);

  // No connectivity (e.g. ConnectivityInterceptor rejected, or connection failed)
  if (err.type == DioExceptionType.connectionError) {
    final isNoInternet = statusCode == null &&
        (err.message?.toLowerCase().contains('internet') == true ||
            err.message?.toLowerCase().contains('connection') == true);
    if (isNoInternet) {
      return const NoConnectionFailure();
    }
    return NetworkFailure(
      message: message,
      code: statusCode,
    );
  }

  // Timeouts (connect, send, receive)
  if (err.type == DioExceptionType.connectionTimeout ||
      err.type == DioExceptionType.sendTimeout ||
      err.type == DioExceptionType.receiveTimeout) {
    return const TimeoutFailure();
  }

  // Server error (5xx)
  if (statusCode != null && statusCode >= 500) {
    return ServerFailure(message: message, code: statusCode);
  }

  // Client error (4xx)
  if (statusCode != null && statusCode >= 400 && statusCode < 500) {
    return ClientFailure(message: message, code: statusCode);
  }

  // Other (e.g. cancel, bad response, unknown)
  if (err.type == DioExceptionType.cancel) {
    return const UnexpectedFailure(message: 'Request was cancelled.');
  }

  return UnexpectedFailure(message: message);
}

/// Tries to get a user-friendly message from response body or DioException.
String _extractMessage(DioException err) {
  final data = err.response?.data;
  if (data is Map<String, dynamic>) {
    final msg = data['message'] ?? data['error'] ?? data['msg'];
    if (msg is String && msg.isNotEmpty) return msg;
  }
  if (data is String && data.isNotEmpty) return data;
  if (err.response?.statusMessage != null && err.response!.statusMessage!.isNotEmpty) {
    return err.response!.statusMessage!;
  }
  return err.message ?? 'Something went wrong. Please try again.';
}
