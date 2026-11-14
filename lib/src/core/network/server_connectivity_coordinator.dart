import 'dart:async';

import 'package:dio/dio.dart';

/// Coordinates global server reachability and offline status across the app.
class ServerConnectivityCoordinator {
  final _controller = StreamController<bool>.broadcast(sync: true);
  bool _isOffline = false;

  bool get isOffline => _isOffline;
  Stream<bool> get stream => _controller.stream;

  void reportOffline() {
    if (!_isOffline) {
      _isOffline = true;
      if (!_controller.isClosed) {
        _controller.add(true);
      }
    }
  }

  void reportOnline() {
    if (_isOffline) {
      _isOffline = false;
      if (!_controller.isClosed) {
        _controller.add(false);
      }
    }
  }

  Future<void> dispose() => _controller.close();
}

/// Dio Interceptor that automatically detects network connection failures or timeouts
/// and notifies [ServerConnectivityCoordinator].
class ServerConnectivityInterceptor extends Interceptor {
  ServerConnectivityInterceptor(this._coordinator);

  final ServerConnectivityCoordinator _coordinator;

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.connectionError ||
        err.type == DioExceptionType.sendTimeout ||
        err.type == DioExceptionType.receiveTimeout) {
      _coordinator.reportOffline();
    }
    handler.next(err);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    _coordinator.reportOnline();
    handler.next(response);
  }
}
