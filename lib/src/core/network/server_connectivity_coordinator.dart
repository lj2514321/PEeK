import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:embyplayer/src/core/network/idempotent_retry_interceptor.dart';
import 'package:embyplayer/src/core/network/network_diagnostic_log.dart';

/// Coordinates global media-server reachability and offline status across the app.
class ServerConnectivityCoordinator {
  ServerConnectivityCoordinator({
    this.offlineFailureThreshold = 2,
    this.failureWindow = const Duration(seconds: 30),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final int offlineFailureThreshold;
  final Duration failureWindow;
  final DateTime Function() _clock;

  final _controller = StreamController<bool>.broadcast(sync: true);
  bool _isOffline = false;
  int _consecutiveFailures = 0;
  DateTime? _firstFailureAt;
  Uri? _trackedServerUri;

  bool get isOffline => _isOffline;
  Stream<bool> get stream => _controller.stream;

  /// Sets the active media server origin whose requests drive connectivity state.
  void setTrackedServer(Uri? baseUri, {bool resetOffline = false}) {
    _trackedServerUri = baseUri;
    _consecutiveFailures = 0;
    _firstFailureAt = null;
    if (resetOffline) {
      reportOnline();
    }
  }

  /// Returns whether [uri] belongs to the currently tracked media server origin.
  bool shouldTrackUri(Uri uri) {
    final tracked = _trackedServerUri;
    if (tracked == null) return true;
    return uri.scheme.toLowerCase() == tracked.scheme.toLowerCase() &&
        uri.host.toLowerCase() == tracked.host.toLowerCase() &&
        _effectivePort(uri) == _effectivePort(tracked);
  }

  static int _effectivePort(Uri uri) {
    if (uri.hasPort) return uri.port;
    return uri.scheme.toLowerCase() == 'https' ? 443 : 80;
  }

  /// Records a foreground transport failure and marks the server offline once
  /// [offlineFailureThreshold] failures occur within [failureWindow].
  void reportTransportFailure() {
    final now = _clock();
    if (_firstFailureAt == null ||
        now.difference(_firstFailureAt!) > failureWindow) {
      _firstFailureAt = now;
      _consecutiveFailures = 1;
    } else {
      _consecutiveFailures++;
    }
    if (_consecutiveFailures >= offlineFailureThreshold) {
      reportOffline();
    }
  }

  void reportOffline() {
    if (!_isOffline) {
      _isOffline = true;
      if (!_controller.isClosed) {
        _controller.add(true);
      }
    }
  }

  void reportOnline() {
    _consecutiveFailures = 0;
    _firstFailureAt = null;
    if (_isOffline) {
      _isOffline = false;
      if (!_controller.isClosed) {
        _controller.add(false);
      }
    }
  }

  Future<void> dispose() => _controller.close();
}

/// Dio Interceptor that automatically detects tracked media-server transport
/// failures, updates [ServerConnectivityCoordinator], and records diagnostics.
class ServerConnectivityInterceptor extends Interceptor {
  ServerConnectivityInterceptor(this._coordinator, {this.diagnosticLog});

  /// Skips both offline reporting and online recovery for probing requests.
  static const ignoreConnectivityKey = 'ignoreConnectivity';

  /// Skips offline reporting when a silent background request fails, while
  /// still allowing successful responses to confirm online state.
  static const backgroundRequestKey = 'backgroundRequest';

  /// Internal flag used by retry attempts so intermediate failures are not
  /// double-counted or logged before retries are exhausted.
  static const suppressOfflineKey = '_suppressOffline';

  static const _startTimeKey = '_requestStartMs';

  final ServerConnectivityCoordinator _coordinator;
  final NetworkDiagnosticLog? diagnosticLog;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_startTimeKey] = DateTime.now().millisecondsSinceEpoch;
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final extra = err.requestOptions.extra;
    final suppressed = extra[suppressOfflineKey] == true;
    final ignoreConnectivity = extra[ignoreConnectivityKey] == true;
    final isBackground = extra[backgroundRequestKey] == true;
    final isTransportFailure = _isTransportFailure(err);
    final statusCode = err.response?.statusCode;

    if (!suppressed &&
        (isTransportFailure || (statusCode != null && statusCode >= 500))) {
      final startMs = extra[_startTimeKey];
      final elapsedMs = startMs is int
          ? DateTime.now().millisecondsSinceEpoch - startMs
          : null;
      final retryAttempts = extra[IdempotentRetryInterceptor.retryCountKey];
      unawaited(
        diagnosticLog?.writeError(
              method: err.requestOptions.method,
              uri: err.requestOptions.uri,
              errorType: err.type.name,
              statusCode: statusCode,
              elapsedMs: elapsedMs,
              retryAttempts: retryAttempts is int ? retryAttempts : 0,
              isBackground: isBackground,
              detail: err.error?.toString() ?? err.message,
            ) ??
            Future<void>.value(),
      );
    }

    if (isTransportFailure &&
        !ignoreConnectivity &&
        !suppressed &&
        !isBackground &&
        _coordinator.shouldTrackUri(err.requestOptions.uri)) {
      _coordinator.reportTransportFailure();
    }
    handler.next(err);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final extra = response.requestOptions.extra;
    if (extra[ignoreConnectivityKey] != true &&
        _coordinator.shouldTrackUri(response.requestOptions.uri)) {
      _coordinator.reportOnline();
    }
    handler.next(response);
  }

  static bool _isTransportFailure(DioException err) {
    return switch (err.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.connectionError ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => true,
      DioExceptionType.unknown =>
        err.error is SocketException || err.error is HttpException,
      DioExceptionType.badCertificate ||
      DioExceptionType.badResponse ||
      DioExceptionType.transformTimeout ||
      DioExceptionType.cancel => false,
    };
  }
}
