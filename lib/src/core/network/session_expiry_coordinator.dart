import 'dart:async';

import 'package:dio/dio.dart';

class SessionExpiryCoordinator {
  SessionExpiryCoordinator({this.pendingTimeout = const Duration(seconds: 20)});

  final _events = StreamController<SessionExpiryEvent>.broadcast(sync: true);
  String? _pendingToken;
  Timer? _pendingTimer;

  /// How long a pending token may suppress duplicates before it is released.
  ///
  /// The player window runs its own provider scope, so a 401 there reaches a
  /// coordinator nobody listens to. Without this timer that token would stay
  /// pending for the life of the process and every later expiry — including one
  /// for a freshly issued token — would be dropped.
  final Duration pendingTimeout;

  Stream<SessionExpiryEvent> get events => _events.stream;

  void notify(String accessToken) {
    if (accessToken.isEmpty || _events.isClosed) return;
    // Concurrent failures for the *same* token collapse into one logout. A
    // different token is a different session and must not be silenced by a
    // stale pending one.
    if (_pendingToken == accessToken) return;
    _pendingToken = accessToken;
    _pendingTimer?.cancel();
    _pendingTimer = Timer(pendingTimeout, () {
      if (_pendingToken == accessToken) _pendingToken = null;
    });
    _events.add(SessionExpiryEvent._(accessToken));
  }

  void acknowledge(SessionExpiryEvent event) {
    if (_pendingToken != event._accessToken) return;
    _pendingToken = null;
    _pendingTimer?.cancel();
    _pendingTimer = null;
  }

  Future<void> dispose() {
    _pendingTimer?.cancel();
    _pendingTimer = null;
    return _events.close();
  }
}

class SessionExpiryEvent {
  const SessionExpiryEvent._(this._accessToken);

  final String _accessToken;

  bool matches(String accessToken) {
    return accessToken == _accessToken;
  }
}

class SessionExpiryInterceptor extends Interceptor {
  SessionExpiryInterceptor(this._coordinator);

  final SessionExpiryCoordinator _coordinator;

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final status = err.response?.statusCode;
    final accessToken = _accessToken(err.requestOptions);
    if ((status == 401 || status == 403) && accessToken != null) {
      _coordinator.notify(accessToken);
    }
    handler.next(err);
  }

  String? _accessToken(RequestOptions request) {
    for (final entry in request.headers.entries) {
      final key = entry.key.toLowerCase();
      if (key == 'x-emby-token' || key == 'x-mediabrowser-token') {
        final value = entry.value?.toString() ?? '';
        if (value.isNotEmpty) return value;
      }
      if (key == 'authorization') {
        final value = entry.value?.toString() ?? '';
        final match = RegExp(r'Token="([^"]+)"').firstMatch(value);
        if (match != null &&
            match.group(1) != null &&
            match.group(1)!.isNotEmpty) {
          return match.group(1);
        }
      }
    }
    return null;
  }
}
