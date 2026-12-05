import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/network/idempotent_retry_interceptor.dart';
import 'package:embyplayer/src/core/network/network_diagnostic_log.dart';
import 'package:embyplayer/src/core/network/server_connectivity_coordinator.dart';
import 'package:embyplayer/src/core/storage/secure_token_store.dart';
import 'package:embyplayer/src/features/servers/data/media_library_service.dart';
import 'package:embyplayer/src/features/servers/data/server_authentication_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlutterSecureStorage.setMockInitialValues({});

  final server = DiscoveredServer(
    kind: ServerKind.emby,
    name: 'Cinema Server',
    version: '4.8.0.0',
    serverId: 'server-1',
    apiBaseUri: Uri.parse('http://127.0.0.1:8096'),
  );
  final account = AuthenticatedServer(
    server: server,
    userId: 'user-1',
    userName: 'admin',
    deviceId: 'device-1',
    accessToken: 'token-123',
  );

  test(
    'Network Resilience: Handles HTTP 401 Unauthenticated exception smoothly',
    () async {
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  response: Response(
                    requestOptions: options,
                    statusCode: 401,
                    statusMessage: 'Unauthorized token expired',
                  ),
                  type: DioExceptionType.badResponse,
                ),
              );
            },
          ),
        );

      final service = ServerAuthenticationService(dio, SecureTokenStore());

      expect(
        () => service.login(
          server: server,
          username: 'admin',
          password: 'wrong-password',
        ),
        throwsA(isA<ServerAuthenticationException>()),
      );
    },
  );

  test(
    'Network Resilience: Maps DioException to specific MediaLibraryException messages',
    () async {
      for (final entry in <(DioExceptionType, String)>[
        (DioExceptionType.connectionTimeout, '连接媒体服务器超时'),
        (DioExceptionType.receiveTimeout, '媒体服务器响应超时'),
        (DioExceptionType.sendTimeout, '向媒体服务器发送请求超时'),
        (DioExceptionType.badCertificate, '证书校验失败'),
        (DioExceptionType.connectionError, '无法连接媒体服务器'),
      ]) {
        final dio = Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                handler.reject(
                  DioException(requestOptions: options, type: entry.$1),
                );
              },
            ),
          );

        final service = MediaLibraryService(dio);
        await expectLater(
          service.getLibraries(account, forceRefresh: true),
          throwsA(
            isA<MediaLibraryException>().having(
              (e) => e.message,
              'message',
              contains(entry.$2),
            ),
          ),
        );
      }
    },
  );

  test(
    'Real HttpServer: IdempotentRetryInterceptor recovers from dropped socket without tripping offline state',
    () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final httpServer = await HttpServer.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        addTearDown(() => httpServer.close(force: true));

        var requestCount = 0;
        httpServer.listen((request) async {
          requestCount++;
          if (requestCount == 1) {
            final socket = await request.response.detachSocket();
            socket.destroy();
            return;
          }
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({'ServerName': 'PEeK-Real', 'ok': true}));
          await request.response.close();
        });

        final coordinator = ServerConnectivityCoordinator();
        addTearDown(coordinator.dispose);
        final tempDir = await Directory.systemTemp.createTemp('peek_net_diag_');
        addTearDown(() => tempDir.delete(recursive: true));
        final diagLog = NetworkDiagnosticLog(directory: tempDir, enabled: true);

        final dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 3),
            receiveTimeout: const Duration(seconds: 3),
          ),
        );
        dio.interceptors.add(
          IdempotentRetryInterceptor(
            dio,
            maxRetries: 2,
            baseDelay: const Duration(milliseconds: 10),
          ),
        );
        dio.interceptors.add(
          ServerConnectivityInterceptor(coordinator, diagnosticLog: diagLog),
        );

        final response = await dio.get<Map<String, dynamic>>(
          'http://127.0.0.1:${httpServer.port}/System/Info/Public',
        );

        expect(response.statusCode, HttpStatus.ok);
        expect(response.data?['ServerName'], 'PEeK-Real');
        expect(requestCount, 2);
        expect(coordinator.isOffline, isFalse);
      }, _PassthroughHttpOverrides());
    },
  );

  test(
    'IdempotentRetryInterceptor does not retry POST or HTTP 404/500 responses',
    () async {
      var get404Calls = 0;
      var postErrorCalls = 0;

      final dio = Dio();
      dio.httpClientAdapter = _CallbackHttpClientAdapter((options) async {
        if (options.method == 'POST') {
          postErrorCalls++;
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        }
        get404Calls++;
        return ResponseBody.fromString(
          '{"error":"not found"}',
          404,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
      dio.interceptors.add(
        IdempotentRetryInterceptor(
          dio,
          maxRetries: 2,
          baseDelay: Duration.zero,
        ),
      );

      await expectLater(
        dio.get<void>('http://127.0.0.1:8096/Items/missing'),
        throwsA(isA<DioException>()),
      );
      await expectLater(
        dio.post<void>('http://127.0.0.1:8096/Users/u/PlayedItems/1'),
        throwsA(isA<DioException>()),
      );

      expect(get404Calls, 1);
      expect(postErrorCalls, 1);
    },
  );

  test(
    'ServerConnectivityInterceptor requires threshold consecutive failures on tracked origin only',
    () async {
      var now = DateTime.utc(2026, 12, 1, 12, 0, 0);
      final coordinator = ServerConnectivityCoordinator(
        offlineFailureThreshold: 2,
        failureWindow: const Duration(seconds: 30),
        clock: () => now,
      )..setTrackedServer(Uri.parse('http://192.168.110.110:8096'));
      addTearDown(coordinator.dispose);

      final tempDir = await Directory.systemTemp.createTemp('peek_net_log_');
      addTearDown(() => tempDir.delete(recursive: true));
      final diagLog = NetworkDiagnosticLog(directory: tempDir, enabled: true);

      var failNext = true;
      var hitCount = 0;
      final dio = Dio();
      dio.httpClientAdapter = _CallbackHttpClientAdapter((options) async {
        hitCount++;
        if (failNext) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
            error: const SocketException('Connection reset'),
          );
        }
        return ResponseBody.fromString(
          '{"Items":[]}',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
      dio.interceptors.add(
        IdempotentRetryInterceptor(
          dio,
          maxRetries: 1,
          baseDelay: Duration.zero,
        ),
      );
      dio.interceptors.add(
        ServerConnectivityInterceptor(coordinator, diagnosticLog: diagLog),
      );

      // 1. Third-party failures never count toward tracked server offline state.
      await expectLater(
        dio.get<void>('https://api.bgm.tv/v0/me?token=secretValue'),
        throwsA(isA<DioException>()),
      );
      await expectLater(
        dio.get<void>('https://api.dandanplay.net/api/v2/comment/1'),
        throwsA(isA<DioException>()),
      );
      expect(coordinator.isOffline, isFalse);

      // 2. Background / ignored tracked failures never trigger offline.
      await expectLater(
        dio.get<void>(
          'http://192.168.110.110:8096/Tags',
          options: Options(
            extra: const {
              ServerConnectivityInterceptor.backgroundRequestKey: true,
            },
          ),
        ),
        throwsA(isA<DioException>()),
      );
      await expectLater(
        dio.get<void>(
          'http://192.168.110.110:8096/System/Info/Public',
          options: Options(
            extra: const {
              ServerConnectivityInterceptor.ignoreConnectivityKey: true,
            },
          ),
        ),
        throwsA(isA<DioException>()),
      );
      expect(coordinator.isOffline, isFalse);

      // 3. First foreground failure stays online; second within window marks offline.
      await expectLater(
        dio.get<void>(
          'http://192.168.110.110:8096/Users/u/Views?api_key=superSecretToken',
        ),
        throwsA(isA<DioException>()),
      );
      expect(coordinator.isOffline, isFalse);

      now = now.add(const Duration(seconds: 5));
      await expectLater(
        dio.get<void>('http://192.168.110.110:8096/Users/u/Items'),
        throwsA(isA<DioException>()),
      );
      expect(coordinator.isOffline, isTrue);

      // 4. Subsequent success restores online state.
      failNext = false;
      await dio.get<void>('http://192.168.110.110:8096/System/Info/Public');
      expect(coordinator.isOffline, isFalse);
      // 6 failed GETs * (1 initial + 1 retry) + 1 final GET = 13 adapter calls.
      expect(hitCount, 13);

      // Verify sanitized diagnostic log was persisted without secret values.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final logFile = diagLog.currentFile;
      expect(await logFile.exists(), isTrue);
      final logContent = await logFile.readAsString();
      expect(logContent, contains('/Users/u/Views'));
      expect(logContent, isNot(contains('superSecretToken')));
      expect(logContent, isNot(contains('secretValue')));
    },
  );

  test(
    'MediaLibraryService coalesces concurrent identical foreground requests',
    () async {
      var networkHits = 0;
      final gate = Completer<void>();
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) async {
              networkHits++;
              await gate.future;
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: options,
                  statusCode: 200,
                  data: const {
                    'TotalRecordCount': 1,
                    'Items': [
                      {
                        'Id': 'lib-1',
                        'Name': 'Movies',
                        'Type': 'CollectionFolder',
                      },
                    ],
                  },
                ),
              );
            },
          ),
        );

      final service = MediaLibraryService(dio);
      final f1 = service.getLibraries(account, forceRefresh: true);
      final f2 = service.getLibraries(account, forceRefresh: true);
      gate.complete();

      final results = await Future.wait([f1, f2]);
      expect(networkHits, 1);
      expect(results[0].single.id, 'lib-1');
      expect(results[1].single.id, 'lib-1');
    },
  );
}

class _PassthroughHttpOverrides extends HttpOverrides {}

class _CallbackHttpClientAdapter implements HttpClientAdapter {
  _CallbackHttpClientAdapter(this._onFetch);

  final Future<ResponseBody> Function(RequestOptions options) _onFetch;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _onFetch(options);
  }

  @override
  void close({bool force = false}) {}
}
