import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:embyplayer/src/core/storage/app_storage_path.dart';
import 'package:embyplayer/src/features/download/data/download_manager_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('peek_dl_test_');
    AppStoragePath.overrideDirectory = tempDir;
  });

  tearDown(() async {
    AppStoragePath.overrideDirectory = null;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'closes RandomAccessFile on mid-stream failure so deleteTask removes partial file',
    () async {
      final dio = Dio();
      dio.httpClientAdapter = _StreamAdapter((options, _) async {
        final controller = StreamController<Uint8List>();
        controller.add(Uint8List.fromList(utf8.encode('partial-bytes')));
        Future<void>.microtask(() {
          controller.addError(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
              message: 'simulated socket drop',
            ),
          );
          controller.close();
        });
        return ResponseBody(
          controller.stream,
          200,
          headers: {
            Headers.contentLengthHeader: ['100'],
          },
        );
      });

      final service = DownloadManagerService(dio: dio, downloadDir: tempDir);
      final task = await service.enqueueTask(
        itemId: 'item-fail',
        title: 'Broken Video',
        url: 'http://127.0.0.1:8096/Videos/item-fail/stream',
        estimatedBytes: 100,
      );

      await _waitUntil(
        () =>
            service.tasks.firstWhere((t) => t.id == task.id).status ==
            DownloadTaskStatus.failed,
      );

      final file = File(task.savePath);
      expect(await file.exists(), isTrue);

      await service.deleteTask(task.id, deleteFile: true);
      expect(service.tasks, isEmpty);
      expect(await file.exists(), isFalse);
    },
  );

  test(
    'enforces maxConcurrentDownloads of 2 and sends Range header on existing bytes',
    () async {
      final startedUrls = <String>[];
      final recordedRanges = <String, String?>{};
      final gate1 = Completer<void>();
      final gate2 = Completer<void>();
      final gate3 = Completer<void>();

      final dio = Dio();
      dio.httpClientAdapter = _StreamAdapter((options, _) async {
        final url = options.uri.toString();
        startedUrls.add(url);
        recordedRanges[url] = options.headers['Range']?.toString();

        final controller = StreamController<Uint8List>();
        final gate = switch (url) {
          final u when u.endsWith('/1') => gate1,
          final u when u.endsWith('/2') => gate2,
          _ => gate3,
        };
        unawaited(
          gate.future.then((_) async {
            controller.add(Uint8List.fromList(utf8.encode('done')));
            await controller.close();
          }),
        );
        return ResponseBody(
          controller.stream,
          200,
          headers: {
            Headers.contentLengthHeader: ['4'],
          },
        );
      });

      final service = DownloadManagerService(dio: dio, downloadDir: tempDir);
      final partialFile = File(
        '${tempDir.path}${Platform.pathSeparator}dl-1.mp4',
      );
      await partialFile.writeAsBytes(utf8.encode('12345'));

      final t1 = await service.enqueueTask(
        itemId: 'dl-1',
        title: 'Task 1',
        url: 'http://127.0.0.1:8096/1',
      );
      final t2 = await service.enqueueTask(
        itemId: 'dl-2',
        title: 'Task 2',
        url: 'http://127.0.0.1:8096/2',
      );
      final t3 = await service.enqueueTask(
        itemId: 'dl-3',
        title: 'Task 3',
        url: 'http://127.0.0.1:8096/3',
      );

      await _waitUntil(() => startedUrls.length == 2);
      expect(service.activeDownloadingCount, 2);
      expect(
        service.tasks.firstWhere((t) => t.id == t3.id).status,
        DownloadTaskStatus.queued,
      );
      expect(recordedRanges['http://127.0.0.1:8096/1'], 'bytes=5-');

      gate1.complete();
      await _waitUntil(() => startedUrls.length == 3);
      expect(
        service.tasks.firstWhere((t) => t.id == t1.id).status,
        DownloadTaskStatus.completed,
      );

      gate2.complete();
      gate3.complete();
      await _waitUntil(
        () => service.tasks.every(
          (t) => t.status == DownloadTaskStatus.completed,
        ),
      );
      expect(
        service.tasks.firstWhere((t) => t.id == t2.id).status,
        DownloadTaskStatus.completed,
      );
      expect(
        service.tasks.firstWhere((t) => t.id == t3.id).status,
        DownloadTaskStatus.completed,
      );
    },
  );
}

class _StreamAdapter implements HttpClientAdapter {
  _StreamAdapter(this.handler);

  final Future<ResponseBody> Function(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
  )
  handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options, requestStream);

  @override
  void close({bool force = false}) {}
}

Future<void> _waitUntil(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for condition');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
