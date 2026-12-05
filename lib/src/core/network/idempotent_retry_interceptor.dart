import 'dart:io';

import 'package:dio/dio.dart';
import 'package:embyplayer/src/core/network/server_connectivity_coordinator.dart';

/// Retries idempotent requests (`GET` / `HEAD`) on transient transport errors
/// such as stale keep-alive socket resets, connection errors, or timeouts.
class IdempotentRetryInterceptor extends Interceptor {
  IdempotentRetryInterceptor(
    this._dio, {
    this.maxRetries = 2,
    this.baseDelay = const Duration(milliseconds: 250),
  });

  /// Request `extra` key to opt out of automatic retries (e.g. manual probes).
  static const noRetryKey = 'noRetry';

  /// Internal `extra` flag set on cloned retry requests to avoid infinite loops.
  static const isRetryAttemptKey = '_isRetryAttempt';

  /// Internal `extra` key recording how many retry attempts were executed.
  static const retryCountKey = '_retryCount';

  final Dio _dio;
  final int maxRetries;
  final Duration baseDelay;

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (maxRetries <= 0 ||
        err.requestOptions.extra[isRetryAttemptKey] == true ||
        err.requestOptions.extra[noRetryKey] == true ||
        !_isIdempotentMethod(err.requestOptions.method) ||
        !_isRetryableError(err)) {
      handler.next(err);
      return;
    }

    var lastError = err;
    for (var attempt = 1; attempt <= maxRetries; attempt++) {
      if (baseDelay > Duration.zero) {
        await Future<void>.delayed(baseDelay * attempt);
      }

      final retryHeaders = Map<String, dynamic>.from(
        lastError.requestOptions.headers,
      );
      if (_shouldForceFreshConnection(lastError)) {
        retryHeaders['Connection'] = 'close';
      }

      final retryExtra =
          Map<String, dynamic>.from(lastError.requestOptions.extra)
            ..[isRetryAttemptKey] = true
            ..[ServerConnectivityInterceptor.suppressOfflineKey] = true
            ..[retryCountKey] = attempt;

      final retryOptions = err.requestOptions.copyWith(
        headers: retryHeaders,
        extra: retryExtra,
      );

      try {
        final response = await _dio.fetch<dynamic>(retryOptions);
        handler.resolve(response);
        return;
      } on DioException catch (retryError) {
        retryError.requestOptions.extra[retryCountKey] = attempt;
        lastError = retryError;
        if (!_isRetryableError(retryError)) {
          break;
        }
      }
    }

    // Clear the inner suppression flag so the outer connectivity & logging
    // interceptor observes the final exhausted failure exactly once.
    lastError.requestOptions.extra.remove(
      ServerConnectivityInterceptor.suppressOfflineKey,
    );
    handler.next(lastError);
  }

  static bool _isIdempotentMethod(String method) {
    final normalized = method.toUpperCase();
    return normalized == 'GET' || normalized == 'HEAD';
  }

  static bool _isRetryableError(DioException error) {
    return switch (error.type) {
      DioExceptionType.connectionError ||
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout => true,
      DioExceptionType.unknown =>
        error.error is SocketException || error.error is HttpException,
      DioExceptionType.sendTimeout ||
      DioExceptionType.transformTimeout ||
      DioExceptionType.badCertificate ||
      DioExceptionType.badResponse ||
      DioExceptionType.cancel => false,
    };
  }

  static bool _shouldForceFreshConnection(DioException error) {
    return error.type == DioExceptionType.connectionError ||
        error.error is HttpException ||
        error.error is SocketException;
  }
}
