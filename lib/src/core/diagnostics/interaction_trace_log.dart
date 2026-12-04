import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:embyplayer/src/core/storage/app_storage_path.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Compile-time switch enabling detailed hit-test, scroll, and detail-page
/// lifecycle tracing to `%LOCALAPPDATA%\PEeK\logs\interaction_trace.log`.
const bool kPeekInteractionTraceEnabled = bool.fromEnvironment(
  'PEEK_INTERACTION_TRACE',
);

/// Separate compile-time opt-in for the Win32 native input probe & platform
/// thread watchdog (`native_input_trace.log`), decoupled from UI trace so
/// frame-timing measurements are not perturbed by watchdog SuspendThread calls.
const bool kPeekNativeInputTraceEnabled = bool.fromEnvironment(
  'PEEK_NATIVE_INPUT_TRACE',
);

/// Records fine-grained pointer hit-test chains, scroll extents, frame stalls,
/// and detail-page loading milestones when `PEEK_INTERACTION_TRACE=true`.
class InteractionTraceLog {
  InteractionTraceLog({
    this.directory,
    this.maxBytes = 512 * 1024,
    DateTime Function()? now,
    this.enabled,
  }) : _now = now ?? DateTime.now;

  static final InteractionTraceLog instance = InteractionTraceLog();

  @visibleForTesting
  static bool? debugOverrideEnabled;

  @visibleForTesting
  static Directory? debugOverrideDirectory;

  final Directory? directory;
  final int maxBytes;
  final DateTime Function() _now;
  final bool? enabled;

  static const MethodChannel _nativeInputTraceChannel = MethodChannel(
    'peek/input_trace',
  );

  Object? _activeToken;
  Map<String, Object?> Function()? _activeSnapshotProvider;
  Stopwatch? _activeDetailStopwatch;
  DateTime? _lastDetailClosedAt;
  int _lastScrollOffsetTraceMs = -1000;
  double? _lastRecordedScrollOffset;

  bool _observersInstalled = false;
  bool _inPointerHandler = false;
  ui.PointerDataPacketCallback? _originalOnPointerDataPacket;
  Timer? _eventLoopProbeTimer;
  Stopwatch? _eventLoopProbeWatch;
  bool _routeTransitionActive = false;
  bool _contentMotionActive = false;
  String _motionSource = 'route';
  final List<int> _transitionBuildUs = <int>[];
  final List<int> _transitionRasterUs = <int>[];
  final List<int> _transitionTotalUs = <int>[];

  bool get isEnabled =>
      enabled ?? debugOverrideEnabled ?? kPeekInteractionTraceEnabled;

  bool get _canWriteToDisk =>
      directory != null ||
      debugOverrideDirectory != null ||
      AppStoragePath.overrideDirectory != null ||
      !Platform.environment.containsKey('FLUTTER_TEST');

  Directory? get _resolvedDirectory {
    if (directory != null) return directory;
    if (debugOverrideDirectory != null) return debugOverrideDirectory;
    try {
      return AppStoragePath.logsDirectory;
    } catch (_) {
      return null;
    }
  }

  File get currentFile => File(
    '${(_resolvedDirectory ?? AppStoragePath.logsDirectory).path}'
    '${Platform.pathSeparator}interaction_trace.log',
  );

  File get previousFile => File(
    '${(_resolvedDirectory ?? AppStoragePath.logsDirectory).path}'
    '${Platform.pathSeparator}interaction_trace.previous.log',
  );

  /// Attaches global pointer, packet, and frame-timing observers when tracing is active.
  void installGlobalObservers() {
    if (!isEnabled || _observersInstalled) return;
    _observersInstalled = true;
    final dispatcher = WidgetsBinding.instance.platformDispatcher;
    if (dispatcher.onPointerDataPacket != _handlePointerDataPacket) {
      _originalOnPointerDataPacket = dispatcher.onPointerDataPacket;
      dispatcher.onPointerDataPacket = _handlePointerDataPacket;
    }
    GestureBinding.instance.pointerRouter.addGlobalRoute(_handlePointerEvent);
    SchedulerBinding.instance.addTimingsCallback(_handleFrameTimings);
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      _eventLoopProbeWatch = Stopwatch()..start();
      _eventLoopProbeTimer?.cancel();
      _eventLoopProbeTimer = Timer.periodic(const Duration(milliseconds: 30), (
        _,
      ) {
        final watch = _eventLoopProbeWatch;
        if (watch == null) return;
        final elapsedMs = watch.elapsedMilliseconds;
        watch
          ..reset()
          ..start();
        if (isEnabled && _shouldTraceGlobalEvents && elapsedMs >= 120) {
          _recordEventLoopStall(elapsedMs);
        }
      });
    }
    if (kPeekNativeInputTraceEnabled &&
        Platform.isWindows &&
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      try {
        unawaited(
          _nativeInputTraceChannel
              .invokeMethod<void>('setEnabled', true)
              .catchError((_) {}),
        );
      } catch (_) {
        // Native input probe is optional and must never break startup.
      }
    }
  }

  /// Registers the currently active detail page state snapshot callback.
  void registerDetailSession(
    Object token,
    Map<String, Object?> Function() snapshotProvider,
  ) {
    if (!isEnabled) return;
    _activeToken = token;
    _activeSnapshotProvider = snapshotProvider;
    _lastDetailClosedAt = null;
    _lastScrollOffsetTraceMs = -1000;
    _lastRecordedScrollOffset = null;
    _activeDetailStopwatch = Stopwatch()..start();
  }

  /// Unregisters the detail page snapshot callback on dispose.
  void unregisterDetailSession(Object token) {
    if (!identical(_activeToken, token)) return;
    _activeToken = null;
    _activeSnapshotProvider = null;
    _activeDetailStopwatch?.stop();
    _activeDetailStopwatch = null;
    _lastScrollOffsetTraceMs = -1000;
    _lastRecordedScrollOffset = null;
    _lastDetailClosedAt = _now();
  }

  bool get _shouldTraceGlobalEvents {
    if (_activeSnapshotProvider != null) return true;
    final closedAt = _lastDetailClosedAt;
    if (closedAt == null) return false;
    return _now().difference(closedAt) <= const Duration(seconds: 2);
  }

  void _handlePointerDataPacket(ui.PointerDataPacket packet) {
    try {
      if (isEnabled && _shouldTraceGlobalEvents) {
        final dispatcher = WidgetsBinding.instance.platformDispatcher;
        final elapsedMs = _activeDetailStopwatch?.elapsedMilliseconds;
        final phase = SchedulerBinding.instance.schedulerPhase.name;
        for (final datum in packet.data) {
          final signalKind = datum.signalKind ?? ui.PointerSignalKind.none;
          final isInterestingSignal =
              signalKind == ui.PointerSignalKind.scroll ||
              signalKind == ui.PointerSignalKind.scrollInertiaCancel;
          final isInterestingChange =
              signalKind == ui.PointerSignalKind.none &&
              (datum.change == ui.PointerChange.down ||
                  datum.change == ui.PointerChange.up ||
                  datum.change == ui.PointerChange.cancel ||
                  datum.change == ui.PointerChange.panZoomStart ||
                  datum.change == ui.PointerChange.panZoomEnd);
          if (!isInterestingSignal && !isInterestingChange) continue;

          final rawDpr =
              dispatcher.view(id: datum.viewId)?.devicePixelRatio ?? 1.0;
          final dpr = rawDpr > 0 ? rawDpr : 1.0;
          record('raw_pointer_packet', {
            'elapsedMs': ?elapsedMs,
            'change': datum.change.name,
            'signalKind': signalKind.name,
            'kind': datum.kind.name,
            'x': _round2(datum.physicalX / dpr),
            'y': _round2(datum.physicalY / dpr),
            'scrollDeltaX': _round2(datum.scrollDeltaX),
            'scrollDeltaY': _round2(datum.scrollDeltaY),
            'buttons': datum.buttons,
            'pointer': datum.pointerIdentifier,
            'phase': phase,
          });
        }
      }
    } catch (error) {
      record('pointer_trace_error', {
        'eventType': 'PointerDataPacket',
        'error': '$error',
      });
    } finally {
      _originalOnPointerDataPacket?.call(packet);
    }
  }

  /// Logs throttled scroll offset transitions while a detail session is active.
  void recordScrollOffset(double pixels, double maxScrollExtent) {
    if (!isEnabled || _activeSnapshotProvider == null) return;
    final watch = _activeDetailStopwatch;
    final elapsedMs = watch?.elapsedMilliseconds ?? 0;
    final prev = _lastRecordedScrollOffset;
    final movingFromZero = (prev == null || prev <= 0.5) && pixels > 0.5;
    if (!movingFromZero && elapsedMs - _lastScrollOffsetTraceMs < 150) {
      return;
    }
    _lastScrollOffsetTraceMs = elapsedMs;
    _lastRecordedScrollOffset = pixels;
    record('scroll_offset', {
      'elapsedMs': elapsedMs,
      'pixels': _round2(pixels),
      'maxScrollExtent': _round2(maxScrollExtent),
    });
  }

  void _handlePointerEvent(PointerEvent event) {
    if (!isEnabled || _inPointerHandler || !_shouldTraceGlobalEvents) return;
    final isDown = event is PointerDownEvent;
    final isUp = event is PointerUpEvent;
    final isCancel = event is PointerCancelEvent;
    final isScroll = event is PointerScrollEvent;
    final isPanZoomStart = event is PointerPanZoomStartEvent;
    final isPanZoomEnd = event is PointerPanZoomEndEvent;
    if (!isDown &&
        !isUp &&
        !isCancel &&
        !isScroll &&
        !isPanZoomStart &&
        !isPanZoomEnd) {
      return;
    }

    _inPointerHandler = true;
    try {
      final detail = _safeSnapshot();
      final elapsedMs = _activeDetailStopwatch?.elapsedMilliseconds;

      if (isDown || isScroll || isPanZoomStart) {
        final hit = HitTestResult();
        WidgetsBinding.instance.hitTestInView(
          hit,
          event.position,
          event.viewId,
        );
        final hitChain = _summarizeHitPath(hit.path);
        if (event is PointerDownEvent) {
          record('pointer_down', {
            'elapsedMs': ?elapsedMs,
            'x': _round2(event.position.dx),
            'y': _round2(event.position.dy),
            'kind': event.kind.name,
            'buttons': event.buttons,
            'pointer': event.pointer,
            'hitCount': hit.path.length,
            'hitChain': hitChain,
            'detail': ?detail,
          });
        } else if (event is PointerScrollEvent) {
          record('pointer_scroll', {
            'elapsedMs': ?elapsedMs,
            'x': _round2(event.position.dx),
            'y': _round2(event.position.dy),
            'scrollDeltaX': _round2(event.scrollDelta.dx),
            'scrollDeltaY': _round2(event.scrollDelta.dy),
            'hitCount': hit.path.length,
            'hitChain': hitChain,
            'detail': ?detail,
          });
        } else if (event is PointerPanZoomStartEvent) {
          record('pointer_pan_zoom_start', {
            'elapsedMs': ?elapsedMs,
            'x': _round2(event.position.dx),
            'y': _round2(event.position.dy),
            'kind': event.kind.name,
            'buttons': event.buttons,
            'pointer': event.pointer,
            'hitCount': hit.path.length,
            'hitChain': hitChain,
            'detail': ?detail,
          });
        }
      } else {
        final eventName = isUp
            ? 'pointer_up'
            : (isCancel ? 'pointer_cancel' : 'pointer_pan_zoom_end');
        record(eventName, {
          'elapsedMs': ?elapsedMs,
          'x': _round2(event.position.dx),
          'y': _round2(event.position.dy),
          'kind': event.kind.name,
          'buttons': event.buttons,
          'pointer': event.pointer,
          'detail': ?detail,
        });
      }
    } catch (error) {
      record('pointer_trace_error', {
        'eventType': '${event.runtimeType}',
        'error': '$error',
      });
    } finally {
      _inPointerHandler = false;
    }
  }

  /// Marks whether a route transition is active so frame timings are aggregated
  /// in memory and flushed once per transition instead of per frame.
  ///
  /// [source] names the motion that opened the window (`anchor-morph`, `spatial`,
  /// `warmup`) so a slow startup frame can be told apart from a slow navigation
  /// without guessing from timestamps.
  void setRouteTransitionActive(bool active, {String source = 'route'}) {
    if (_routeTransitionActive == active) return;
    final wasAggregating = _motionAggregating;
    _routeTransitionActive = active;
    _updateMotionAggregation(active, source, wasAggregating);
  }

  /// Marks whether a whole page is being animated in the tab stack.
  ///
  /// Tab switches never touch the route machinery above, so without this signal
  /// a cold first switch would only ever show up as an unattributed
  /// `ui_frame_stall`.
  void setContentMotionActive(bool active) {
    if (_contentMotionActive == active) return;
    final wasAggregating = _motionAggregating;
    _contentMotionActive = active;
    _updateMotionAggregation(active, 'tab', wasAggregating);
  }

  bool get _motionAggregating => _routeTransitionActive || _contentMotionActive;

  /// Opens an aggregation window on the first active signal and flushes it when
  /// the last one ends, so overlapping motion stays in one summary.
  ///
  /// [wasAggregating] must be read *before* the caller flips its flag, otherwise
  /// the first signal of a window looks like a second one and inherits the
  /// previous summary's label.
  void _updateMotionAggregation(
    bool active,
    String source,
    bool wasAggregating,
  ) {
    if (active) {
      if (!wasAggregating) {
        _transitionBuildUs.clear();
        _transitionRasterUs.clear();
        _transitionTotalUs.clear();
        _motionSource = source;
      } else if (!_motionSource.contains(source)) {
        _motionSource = '$_motionSource+$source';
      }
      return;
    }
    if (_motionAggregating) return;
    _flushMotionSummary();
  }

  void _flushMotionSummary() {
    if (!isEnabled || _transitionTotalUs.isEmpty) {
      _transitionBuildUs.clear();
      _transitionRasterUs.clear();
      _transitionTotalUs.clear();
      return;
    }
    final builds = List<int>.from(_transitionBuildUs)..sort();
    final rasters = List<int>.from(_transitionRasterUs)..sort();
    final totals = List<int>.from(_transitionTotalUs)..sort();
    final jankFrames = _transitionTotalUs.where((us) => us > 16667).length;
    final severeJankFrames = _transitionTotalUs
        .where((us) => us > 33333)
        .length;
    _transitionBuildUs.clear();
    _transitionRasterUs.clear();
    _transitionTotalUs.clear();
    record('transition_perf_summary', {
      'source': _motionSource,
      'frames': totals.length,
      'jankFrames': jankFrames,
      'severeJankFrames': severeJankFrames,
      'buildP50Ms': _percentileMs(builds, 0.50),
      'buildMaxMs': _round1(builds.last / 1000.0),
      'rasterP50Ms': _percentileMs(rasters, 0.50),
      'rasterP90Ms': _percentileMs(rasters, 0.90),
      'rasterMaxMs': _round1(rasters.last / 1000.0),
      'totalP50Ms': _percentileMs(totals, 0.50),
      'totalP90Ms': _percentileMs(totals, 0.90),
      'totalMaxMs': _round1(totals.last / 1000.0),
      'detail': ?_safeSnapshot(),
    });
  }

  void _recordTransitionTimingMicros(int buildUs, int rasterUs, int totalUs) {
    if (!_motionAggregating) return;
    _transitionBuildUs.add(buildUs);
    _transitionRasterUs.add(rasterUs);
    _transitionTotalUs.add(totalUs);
  }

  @visibleForTesting
  void recordTransitionTimingForTesting(
    Duration build,
    Duration raster,
    Duration total,
  ) {
    if (!isEnabled) return;
    _recordTransitionTimingMicros(
      build.inMicroseconds,
      raster.inMicroseconds,
      total.inMicroseconds,
    );
  }

  void _handleFrameTimings(List<FrameTiming> timings) {
    if (!isEnabled) return;
    for (final timing in timings) {
      if (_motionAggregating) {
        _recordTransitionTimingMicros(
          timing.buildDuration.inMicroseconds,
          timing.rasterDuration.inMicroseconds,
          timing.totalSpan.inMicroseconds,
        );
      }
      if (!_shouldTraceGlobalEvents) continue;
      final totalMs = timing.totalSpan.inMilliseconds;
      if (totalMs < 80) continue;
      record('ui_frame_stall', {
        'elapsedMs': ?_activeDetailStopwatch?.elapsedMilliseconds,
        'motion': _motionAggregating ? _motionSource : null,
        'buildMs': timing.buildDuration.inMilliseconds,
        'rasterMs': timing.rasterDuration.inMilliseconds,
        'totalMs': totalMs,
        'detail': ?_safeSnapshot(),
      });
    }
  }

  Map<String, Object?>? _safeSnapshot() {
    final provider = _activeSnapshotProvider;
    if (provider == null) return null;
    try {
      return provider();
    } catch (_) {
      return null;
    }
  }

  List<String> _summarizeHitPath(Iterable<HitTestEntry> path) {
    final summary = <String>[];
    var index = 0;
    for (final entry in path) {
      if (index >= 12) break;
      final target = entry.target;
      final type = target.runtimeType.toString();
      if (target is RenderIgnorePointer) {
        summary.add('$type(ignoring=${target.ignoring})');
      } else if (target is RenderAbsorbPointer) {
        summary.add('$type(absorbing=${target.absorbing})');
      } else if (target is RenderClipRRect) {
        summary.add(
          '$type(clip=${target.clipBehavior.name},hasClipper=${target.clipper != null})',
        );
      } else if (target is RenderBox && target.hasSize) {
        summary.add(
          '$type@${target.size.width.round()}x${target.size.height.round()}',
        );
      } else {
        summary.add(type);
      }
      index++;
    }
    return summary;
  }

  /// Appends a trace record synchronously to `interaction_trace.log`.
  void record(String event, [Map<String, Object?> fields = const {}]) {
    if (!isEnabled || !_canWriteToDisk) return;
    final dir = _resolvedDirectory;
    if (dir == null) return;

    final record = <String, Object?>{
      'timestamp': _now().toUtc().toIso8601String(),
      'event': event,
      ...fields,
    };
    final line = '${jsonEncode(record)}\n';

    try {
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      final file = File(
        '${dir.path}${Platform.pathSeparator}interaction_trace.log',
      );
      final prev = File(
        '${dir.path}${Platform.pathSeparator}interaction_trace.previous.log',
      );
      final incomingBytes = utf8.encode(line).length;
      if (file.existsSync() && file.lengthSync() + incomingBytes > maxBytes) {
        if (prev.existsSync()) prev.deleteSync();
        file.renameSync(prev.path);
      }
      file.writeAsStringSync(line, mode: FileMode.append, flush: false);
    } on FileSystemException {
      // Telemetry failures must never disrupt interaction.
    } catch (_) {
      // Ignore unexpected serialization or filesystem issues.
    }
  }

  void _recordEventLoopStall(int stallMs) {
    record('dart_event_loop_stall', {
      'elapsedMs': ?_activeDetailStopwatch?.elapsedMilliseconds,
      'stallMs': stallMs,
      'phase': SchedulerBinding.instance.schedulerPhase.name,
      'detail': ?_safeSnapshot(),
    });
  }

  @visibleForTesting
  void recordEventLoopStallForTesting(int stallMs) {
    if (!isEnabled || !_shouldTraceGlobalEvents || stallMs < 120) return;
    _recordEventLoopStall(stallMs);
  }

  @visibleForTesting
  void removeGlobalObserversForTesting() {
    if (!_observersInstalled) return;
    _observersInstalled = false;
    _eventLoopProbeTimer?.cancel();
    _eventLoopProbeTimer = null;
    _eventLoopProbeWatch?.stop();
    _eventLoopProbeWatch = null;
    final dispatcher = WidgetsBinding.instance.platformDispatcher;
    if (dispatcher.onPointerDataPacket == _handlePointerDataPacket) {
      dispatcher.onPointerDataPacket = _originalOnPointerDataPacket;
    }
    _originalOnPointerDataPacket = null;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(
      _handlePointerEvent,
    );
    SchedulerBinding.instance.removeTimingsCallback(_handleFrameTimings);
    _activeToken = null;
    _activeSnapshotProvider = null;
    _activeDetailStopwatch = null;
    _lastScrollOffsetTraceMs = -1000;
    _lastRecordedScrollOffset = null;
    _lastDetailClosedAt = null;
    _routeTransitionActive = false;
    _contentMotionActive = false;
    _transitionBuildUs.clear();
    _transitionRasterUs.clear();
    _transitionTotalUs.clear();
  }

  static double _percentileMs(List<int> sortedMicros, double percentile) {
    final index = ((sortedMicros.length - 1) * percentile).round().clamp(
      0,
      sortedMicros.length - 1,
    );
    return _round1(sortedMicros[index] / 1000.0);
  }

  static double _round1(double value) => (value * 10).round() / 10.0;

  static double _round2(double value) => (value * 100).round() / 100.0;
}
