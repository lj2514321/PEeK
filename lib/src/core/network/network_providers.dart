import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:embyplayer/src/core/network/idempotent_retry_interceptor.dart';
import 'package:embyplayer/src/core/network/network_diagnostic_log.dart';
import 'package:embyplayer/src/core/network/server_connectivity_coordinator.dart';
import 'package:embyplayer/src/core/network/session_expiry_coordinator.dart';
import 'package:embyplayer/src/core/storage/media_cache_store.dart';
import 'package:embyplayer/src/core/storage/search_history_store.dart';
import 'package:embyplayer/src/core/storage/secure_token_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Shared transport-level providers. Application composition lives in
// src/app/app_providers.dart — core must not depend on any feature.
export 'package:embyplayer/src/core/network/server_connectivity_coordinator.dart';

final sessionExpiryProvider = Provider<SessionExpiryCoordinator>((ref) {
  final coordinator = SessionExpiryCoordinator();
  ref.onDispose(coordinator.dispose);
  return coordinator;
});

final serverConnectivityProvider = Provider<ServerConnectivityCoordinator>((
  ref,
) {
  final coordinator = ServerConnectivityCoordinator();
  ref.onDispose(coordinator.dispose);
  return coordinator;
});

final networkDiagnosticLogProvider = Provider<NetworkDiagnosticLog>((ref) {
  return NetworkDiagnosticLog();
});

final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 15),
      headers: const {'Accept': 'application/json'},
    ),
  );
  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () {
      final client = HttpClient();
      client.idleTimeout = const Duration(seconds: 10);
      client.maxConnectionsPerHost = 12;
      return client;
    },
  );
  dio.interceptors.add(IdempotentRetryInterceptor(dio));
  dio.interceptors.add(
    SessionExpiryInterceptor(ref.watch(sessionExpiryProvider)),
  );
  dio.interceptors.add(
    ServerConnectivityInterceptor(
      ref.watch(serverConnectivityProvider),
      diagnosticLog: ref.watch(networkDiagnosticLogProvider),
    ),
  );
  return dio;
});

/// Dedicated Dio client for third-party APIs (e.g. Bangumi, DandanPlay) so
/// external network failures never affect media-server connectivity or auth state.
final externalDioProvider = Provider<Dio>((ref) {
  return Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 10),
      headers: const {'Accept': 'application/json'},
    ),
  );
});

final mediaCacheStoreProvider = Provider<MediaCacheStore>((ref) {
  final store = JsonFileMediaCacheStore(
    persistDebounce: const Duration(milliseconds: 350),
  );
  ref.onDispose(store.dispose);
  return store;
});

final searchHistoryStoreProvider = Provider<SearchHistoryStore>((ref) {
  return JsonSearchHistoryStore();
});

final secureTokenStoreProvider = Provider<SecureTokenStore>((ref) {
  return SecureTokenStore();
});
