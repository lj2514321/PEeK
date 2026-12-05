import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/app/theme.dart';
import 'package:embyplayer/src/core/diagnostics/interaction_trace_log.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/features/details/presentation/media_detail_page.dart';
import 'package:embyplayer/src/features/servers/data/media_library_service.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'records detail lifecycle, pointer hitChain, scroll delta, and action tap when enabled',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dir = Directory.systemTemp.createTempSync(
        'peek_interaction_trace_test_',
      );
      addTearDown(() {
        InteractionTraceLog.instance.removeGlobalObserversForTesting();
        InteractionTraceLog.debugOverrideEnabled = null;
        InteractionTraceLog.debugOverrideDirectory = null;
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      InteractionTraceLog.debugOverrideEnabled = true;
      InteractionTraceLog.debugOverrideDirectory = dir;
      final dispatcher = tester.binding.platformDispatcher;
      final originalPacketCallback = dispatcher.onPointerDataPacket;
      InteractionTraceLog.instance.installGlobalObservers();
      expect(
        identical(dispatcher.onPointerDataPacket, originalPacketCallback),
        isFalse,
      );

      final similarCompleter = Completer<List<MediaItem>>();
      final service = _TraceDetailService(similarCompleter);
      final account = AuthenticatedServer(
        server: DiscoveredServer(
          kind: ServerKind.jellyfin,
          name: 'Trace Server',
          version: '10.11.6',
          serverId: 'srv-1',
          apiBaseUri: Uri.parse('http://192.168.1.20:8096'),
        ),
        userId: 'user-1',
        userName: 'Tester',
        deviceId: 'dev-1',
        accessToken: 'tok-1',
      );
      const initialItem = MediaItem(
        id: 'movie-trace-1',
        name: 'Trace Movie',
        kind: MediaItemKind.movie,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaLibraryProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: MediaDetailPage(account: account, initialItem: initialItem),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('detail-favorite-button')));
      await tester.pump();

      // Send a raw PointerDataPacket (down -> up -> cancel) through PlatformDispatcher.
      dispatcher.onPointerDataPacket?.call(
        const ui.PointerDataPacket(
          data: [
            ui.PointerData(
              change: ui.PointerChange.down,
              kind: ui.PointerDeviceKind.mouse,
              physicalX: 500,
              physicalY: 360,
              buttons: 1,
              pointerIdentifier: 99,
            ),
            ui.PointerData(
              change: ui.PointerChange.up,
              kind: ui.PointerDeviceKind.mouse,
              physicalX: 500,
              physicalY: 360,
              pointerIdentifier: 99,
            ),
            ui.PointerData(
              change: ui.PointerChange.down,
              kind: ui.PointerDeviceKind.mouse,
              physicalX: 500,
              physicalY: 360,
              buttons: 1,
              pointerIdentifier: 98,
            ),
            ui.PointerData(
              change: ui.PointerChange.cancel,
              kind: ui.PointerDeviceKind.mouse,
              physicalX: 500,
              physicalY: 360,
              pointerIdentifier: 98,
            ),
          ],
        ),
      );
      await tester.pump();

      await tester.sendEventToBinding(
        const PointerScrollEvent(
          position: Offset(640, 420),
          scrollDelta: Offset(0, 180),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      await tester.sendEventToBinding(
        const PointerPanZoomStartEvent(
          pointer: 101,
          position: Offset(640, 420),
        ),
      );
      await tester.sendEventToBinding(
        const PointerPanZoomEndEvent(pointer: 101, position: Offset(640, 420)),
      );
      await tester.pump();

      similarCompleter.complete(const []);
      await tester.pumpAndSettle();

      InteractionTraceLog.instance.recordEventLoopStallForTesting(245);

      InteractionTraceLog.instance.removeGlobalObserversForTesting();
      expect(
        identical(dispatcher.onPointerDataPacket, originalPacketCallback),
        isTrue,
      );

      final logFile = InteractionTraceLog.instance.currentFile;
      expect(logFile.existsSync(), isTrue);
      final records = logFile
          .readAsLinesSync()
          .where((l) => l.trim().isNotEmpty)
          .map((l) => jsonDecode(l) as Map<String, dynamic>)
          .toList();

      final events = records.map((r) => r['event'] as String).toList();
      expect(
        events,
        containsAll([
          'detail_init',
          'detail_load_start',
          'detail_load_part',
          'raw_pointer_packet',
          'pointer_down',
          'pointer_up',
          'pointer_cancel',
          'pointer_scroll',
          'pointer_pan_zoom_start',
          'pointer_pan_zoom_end',
          'scroll_offset',
          'dart_event_loop_stall',
          'detail_action_tap',
          'detail_load_done',
        ]),
      );

      final rawPackets = records
          .where((r) => r['event'] == 'raw_pointer_packet')
          .toList();
      expect(rawPackets.any((r) => r['change'] == 'down'), isTrue);
      expect(rawPackets.any((r) => r['change'] == 'up'), isTrue);
      expect(rawPackets.any((r) => r['change'] == 'cancel'), isTrue);

      final pointerDown = records.firstWhere(
        (r) => r['event'] == 'pointer_down',
      );
      expect(pointerDown['hitChain'], isA<List<dynamic>>());
      expect((pointerDown['hitChain'] as List<dynamic>), isNotEmpty);
      expect(
        (pointerDown['detail'] as Map<String, dynamic>)['maxScrollExtent'],
        greaterThan(0),
      );

      final pointerScroll = records.firstWhere(
        (r) => r['event'] == 'pointer_scroll',
      );
      expect(pointerScroll['scrollDeltaY'], 180.0);

      final scrollOffset = records.firstWhere(
        (r) => r['event'] == 'scroll_offset',
      );
      expect(scrollOffset['pixels'], greaterThan(0));

      final actionTap = records.firstWhere(
        (r) => r['event'] == 'detail_action_tap',
      );
      expect(actionTap['action'], 'favorite');
    },
  );

  test(
    'records transition_perf_summary once per transition without enabling native probe by default',
    () {
      expect(kPeekNativeInputTraceEnabled, isFalse);

      final dir = Directory.systemTemp.createTempSync(
        'peek_transition_perf_summary_',
      );
      addTearDown(() {
        InteractionTraceLog.instance.removeGlobalObserversForTesting();
        InteractionTraceLog.debugOverrideEnabled = null;
        InteractionTraceLog.debugOverrideDirectory = null;
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      InteractionTraceLog.debugOverrideEnabled = true;
      InteractionTraceLog.debugOverrideDirectory = dir;

      final trace = InteractionTraceLog.instance;
      trace.setRouteTransitionActive(true);
      trace.recordTransitionTimingForTesting(
        const Duration(microseconds: 2000),
        const Duration(microseconds: 6000),
        const Duration(microseconds: 8500),
      );
      trace.recordTransitionTimingForTesting(
        const Duration(microseconds: 3000),
        const Duration(microseconds: 15000),
        const Duration(microseconds: 19000),
      );
      trace.recordTransitionTimingForTesting(
        const Duration(microseconds: 4000),
        const Duration(microseconds: 31000),
        const Duration(microseconds: 36000),
      );
      trace.setRouteTransitionActive(false);
      // Duplicate false is a no-op and must not flush another summary.
      trace.setRouteTransitionActive(false);

      final lines = trace.currentFile
          .readAsLinesSync()
          .where((l) => l.trim().isNotEmpty)
          .map((l) => jsonDecode(l) as Map<String, dynamic>)
          .toList();
      expect(lines, hasLength(1));

      final summary = lines.single;
      expect(summary['event'], 'transition_perf_summary');
      expect(summary['frames'], 3);
      expect(summary['jankFrames'], 2);
      expect(summary['severeJankFrames'], 1);
      expect(summary['buildP50Ms'], 3.0);
      expect(summary['buildMaxMs'], 4.0);
      expect(summary['rasterP50Ms'], 15.0);
      expect(summary['rasterP90Ms'], 31.0);
      expect(summary['rasterMaxMs'], 31.0);
      expect(summary['totalP50Ms'], 19.0);
      expect(summary['totalP90Ms'], 36.0);
      expect(summary['totalMaxMs'], 36.0);
    },
  );

  test(
    'summary names the motion that opened it so warmup is not read as a push',
    () {
      final dir = Directory.systemTemp.createTempSync('peek_motion_source_');
      addTearDown(() {
        InteractionTraceLog.instance.removeGlobalObserversForTesting();
        InteractionTraceLog.debugOverrideEnabled = null;
        InteractionTraceLog.debugOverrideDirectory = null;
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      InteractionTraceLog.debugOverrideEnabled = true;
      InteractionTraceLog.debugOverrideDirectory = dir;
      final trace = InteractionTraceLog.instance;

      List<Map<String, dynamic>> summaries() => trace.currentFile
          .readAsLinesSync()
          .where((l) => l.trim().isNotEmpty)
          .map((l) => jsonDecode(l) as Map<String, dynamic>)
          .where((m) => m['event'] == 'transition_perf_summary')
          .toList();

      const frame = Duration(microseconds: 6000);
      void oneFrame() =>
          trace.recordTransitionTimingForTesting(frame, frame, frame);

      // A route flight carries the source its widget asked for.
      trace.setRouteTransitionActive(true, source: 'warmup');
      oneFrame();
      trace.setRouteTransitionActive(false);
      expect(summaries().single['source'], 'warmup');

      // A tab switch is attributed even though no route ever started.
      trace.setContentMotionActive(true);
      oneFrame();
      trace.setContentMotionActive(false);
      expect(summaries().last['source'], 'tab');

      // Overlapping motion stays in one window and names both signals.
      trace.setRouteTransitionActive(true, source: 'anchor-morph');
      trace.setContentMotionActive(true);
      oneFrame();
      trace.setRouteTransitionActive(false);
      expect(
        summaries().length,
        2,
        reason: 'the tab signal still holds the window open',
      );
      trace.setContentMotionActive(false);
      expect(summaries().last['source'], 'anchor-morph+tab');
      expect(summaries().last['frames'], 1);
    },
  );

  test(
    'scroll motion emits transition_perf_summary with source scroll',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'scroll_trace_test_',
      );
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final trace = InteractionTraceLog(directory: tempDir, enabled: true);
      const frame = Duration(microseconds: 7000);

      trace.beginScrollMotion();
      trace.beginScrollMotion();
      trace.recordTransitionTimingForTesting(frame, frame, frame);
      trace.endScrollMotion();
      expect(trace.currentFile.existsSync(), isFalse);

      trace.endScrollMotion();
      final lines = trace.currentFile
          .readAsLinesSync()
          .map((line) => jsonDecode(line) as Map<String, Object?>)
          .toList();
      expect(lines.length, 1);
      expect(lines.single['event'], 'transition_perf_summary');
      expect(lines.single['source'], 'scroll');
      expect(lines.single['frames'], 1);
    },
  );

  test(
    'buffered async logging coalesces writes off the caller and rotates cleanly',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'buffered_trace_test_',
      );
      final trace = InteractionTraceLog(
        directory: tempDir,
        maxBytes: 220,
        enabled: true,
        bufferWritesForTesting: true,
      );
      addTearDown(() async {
        trace.resetForTesting();
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      // Recording small batches stays buffered in memory without immediate blocking I/O.
      trace.record('buffered_one', {'index': 1});
      trace.record('buffered_two', {'index': 2});
      expect(trace.currentFile.existsSync(), isFalse);

      // Waiting past the 250ms coalesce window flushes both records asynchronously.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      await trace.flushForTesting();
      expect(trace.currentFile.existsSync(), isTrue);

      final firstBatch = trace.currentFile
          .readAsLinesSync()
          .where((line) => line.trim().isNotEmpty)
          .map((line) => jsonDecode(line) as Map<String, Object?>)
          .toList();
      expect(
        firstBatch.map((e) => e['event']),
        equals(['buffered_one', 'buffered_two']),
      );

      // Larger burst triggers batch flush & async log rotation once maxBytes is exceeded.
      for (var i = 0; i < 6; i++) {
        trace.record('buffered_rotate', {'index': i, 'pad': '0123456789'});
      }
      await trace.flushForTesting();
      expect(trace.previousFile.existsSync(), isTrue);
      expect(trace.currentFile.existsSync(), isTrue);
    },
  );
}

class _TraceDetailService extends MediaLibraryService {
  _TraceDetailService(this._similarCompleter) : super(Dio());

  final Completer<List<MediaItem>> _similarCompleter;

  @override
  Future<MediaItem> getItem(
    AuthenticatedServer account,
    String itemId, {
    bool forceRefresh = false,
  }) async {
    return MediaItem(
      id: itemId,
      name: 'Trace Movie',
      kind: MediaItemKind.movie,
      overview: 'Overview for interaction trace verification.',
      productionYear: 2026,
      runTime: const Duration(minutes: 110),
      people: [
        for (var i = 0; i < 6; i++)
          MediaPerson(
            id: 'person-$i',
            name: 'Actor $i',
            type: 'Actor',
            role: 'Role $i',
          ),
      ],
    );
  }

  @override
  Future<List<MediaItem>> getSimilar(
    AuthenticatedServer account,
    String itemId, {
    int limit = 12,
    bool forceRefresh = false,
  }) => _similarCompleter.future;

  @override
  Future<List<MediaItem>> getCollectionsForItem(
    AuthenticatedServer account,
    String itemId, {
    bool forceRefresh = false,
  }) async => const [];

  @override
  Future<void> setFavorite(
    AuthenticatedServer account,
    String itemId, {
    required bool favorite,
  }) async {}
}
