import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:embyplayer/src/core/diagnostics/interaction_trace_log.dart';
import 'package:embyplayer/src/core/presentation/peek_anchor_transition.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:embyplayer/src/core/storage/app_storage_path.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// A three-stop ambient gradient palette derived from media artwork,
/// pre-graded for the dark cinema canvas: a vibrant primary wash, a muted
/// secondary transition, and a deep near-black base stop.
@immutable
class AmbientPalette {
  const AmbientPalette({
    required this.primary,
    required this.secondary,
    required this.base,
  });

  /// Dominant vibrant hue, lightness clamped into the 0.26–0.40 band.
  final Color primary;

  /// Supporting hue at least 30° away from [primary], or a muted variant.
  final Color secondary;

  /// Deep canvas stop derived from the primary hue at very low lightness.
  final Color base;

  List<Color> get gradient => [primary, secondary, base];

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AmbientPalette &&
          other.primary == primary &&
          other.secondary == secondary &&
          other.base == base;

  @override
  int get hashCode => Object.hash(primary, secondary, base);
}

/// Extracts [AmbientPalette]s from artwork with a tiny decode (48px wide),
/// hue-bucketed voting and cinema grading. Results are cached in a small LRU
/// so carousel round-trips are instant. All failures degrade to `null` and
/// callers fall back to the fixed hash themes.
abstract final class AmbientPaletteExtractor {
  static const int _cacheLimit = 256;
  static const Duration _decodeTimeout = Duration(seconds: 3);
  static const Duration _persistDebounce = Duration(milliseconds: 400);

  // ignore: prefer_collection_literals
  static final LinkedHashMap<String, AmbientPalette> _cache =
      LinkedHashMap<String, AmbientPalette>();
  static final Set<String> _inFlight = <String>{};
  static Future<void> _readbackQueue = Future<void>.value();
  static Future<void> _persistQueue = Future<void>.value();
  static Timer? _persistTimer;
  static bool _loadedFromDisk = false;

  @visibleForTesting
  static Directory? debugOverrideDirectory;

  static String _keyFor(Uri uri) => PeekMediaImageCache.keyFor(uri);

  static Directory? _resolveDirectory([Directory? explicit]) {
    if (explicit != null) return explicit;
    if (debugOverrideDirectory != null) return debugOverrideDirectory;
    if (Platform.environment.containsKey('FLUTTER_TEST') &&
        AppStoragePath.overrideDirectory == null) {
      return null;
    }
    try {
      return AppStoragePath.defaultDirectory;
    } catch (_) {
      return null;
    }
  }

  static File _cacheFileIn(Directory dir) =>
      File('${dir.path}${Platform.pathSeparator}ambient_palettes_v1.json');

  static void _put(String key, AmbientPalette palette) {
    _cache.remove(key);
    _cache[key] = palette;
    while (_cache.length > _cacheLimit) {
      _cache.remove(_cache.keys.first);
    }
  }

  /// Loads previously persisted palettes once at startup so ambient backdrop
  /// washes render immediately without waiting for GPU readback.
  static Future<void> loadPersistedCache({Directory? directory}) async {
    final dir = _resolveDirectory(directory);
    if (dir == null) return;
    if (_loadedFromDisk && directory == null) return;
    _loadedFromDisk = true;
    try {
      final file = _cacheFileIn(dir);
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      final rawEntries = decoded is Map ? decoded['entries'] : null;
      if (rawEntries is! Map) return;
      for (final entry in rawEntries.entries) {
        final key = entry.key;
        final value = entry.value;
        if (key is! String || value is! List || value.length < 3) continue;
        final c0 = value[0];
        final c1 = value[1];
        final c2 = value[2];
        if (c0 is! int || c1 is! int || c2 is! int) continue;
        _put(
          key,
          AmbientPalette(
            primary: Color(c0),
            secondary: Color(c1),
            base: Color(c2),
          ),
        );
      }
    } catch (_) {
      // Corrupted or unreadable palette cache degrades gracefully to re-extract.
    }
  }

  static void _schedulePersist({Directory? directory}) {
    final dir = _resolveDirectory(directory);
    if (dir == null) return;
    _persistTimer?.cancel();
    _persistTimer = Timer(_persistDebounce, () {
      _persistTimer = null;
      unawaited(_persistNow(dir));
    });
  }

  static Future<void> _persistNow(Directory dir) {
    final snapshot = jsonEncode({
      'version': 1,
      'entries': {
        for (final entry in _cache.entries)
          entry.key: [
            entry.value.primary.toARGB32(),
            entry.value.secondary.toARGB32(),
            entry.value.base.toARGB32(),
          ],
      },
    });
    _persistQueue = _persistQueue.catchError((_) {}).then((_) async {
      try {
        await dir.create(recursive: true);
        await _cacheFileIn(dir).writeAsString(snapshot, flush: false);
      } catch (_) {
        // Palette persistence is best-effort and must never fail UI work.
      }
    });
    return _persistQueue;
  }

  @visibleForTesting
  static Future<void> flushPersistenceForTesting({Directory? directory}) async {
    _persistTimer?.cancel();
    _persistTimer = null;
    final dir = _resolveDirectory(directory);
    if (dir != null) {
      await _persistNow(dir);
    }
    await _persistQueue;
  }

  /// Synchronous cache lookup; null when no palette has been extracted yet.
  static AmbientPalette? peek(Uri uri) => _cache[_keyFor(uri)];

  /// Whether a decode for [uri] is currently running (dedupes kicks).
  static bool isInFlight(Uri uri) => _inFlight.contains(_keyFor(uri));

  @visibleForTesting
  static void seedForTesting(Uri uri, AmbientPalette palette) {
    _put(_keyFor(uri), palette);
    _schedulePersist();
  }

  @visibleForTesting
  static void clearForTesting() {
    _persistTimer?.cancel();
    _persistTimer = null;
    _loadedFromDisk = false;
    _cache.clear();
    _inFlight.clear();
  }

  static Future<AmbientPalette?> extract(
    Uri uri, {
    Map<String, String> headers = const {},
  }) async {
    final key = _keyFor(uri);
    final cached = _cache[key];
    if (cached != null) return cached;
    if (!_inFlight.add(key)) return null;
    try {
      final provider = PeekMediaImage.provider(
        uri,
        headers: headers,
        kind: PeekMediaImageKind.backdrop,
        memCacheWidth: 48,
      );
      final image = await _decode(provider).timeout(_decodeTimeout);
      try {
        final palette = await _enqueueReadback(() => derive(image));
        if (palette != null) {
          _put(key, palette);
          _schedulePersist();
        }
        return palette;
      } finally {
        image.dispose();
      }
    } catch (_) {
      return null;
    } finally {
      _inFlight.remove(key);
    }
  }

  static Future<T> _enqueueReadback<T>(Future<T> Function() task) {
    final completer = Completer<T>();
    _readbackQueue = _readbackQueue.catchError((_) {}).then((_) async {
      try {
        if (!Platform.environment.containsKey('FLUTTER_TEST')) {
          var waited = false;
          for (
            var attempts = 0;
            attempts < 20 &&
                (PeekSharedFlight.glassBlurPaused ||
                    PeekScrollMotion.isActive ||
                    InteractionTraceLog.instance.isScrollMotionActive);
            attempts++
          ) {
            waited = true;
            await Future<void>.delayed(const Duration(milliseconds: 120));
          }
          if (waited) {
            await Future<void>.delayed(const Duration(milliseconds: 120));
          }
          final result = await SchedulerBinding.instance.scheduleTask<T>(
            task,
            Priority.idle,
          );
          completer.complete(result);
        } else {
          completer.complete(await task());
        }
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  static Future<ui.Image> _decode(ImageProvider provider) {
    final completer = Completer<ui.Image>();
    final stream = provider.resolve(const ImageConfiguration());
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!completer.isCompleted) completer.complete(info.image);
        stream.removeListener(listener);
      },
      onError: (Object error, _) {
        if (!completer.isCompleted) completer.completeError(error);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return completer.future;
  }

  /// Hue-bucketed dominant color extraction with cinema grading.
  /// Visible for testing: accepts any decoded [ui.Image].
  static Future<AmbientPalette?> derive(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;

    const bucketCount = 12;
    final bucketR = List<double>.filled(bucketCount, 0);
    final bucketG = List<double>.filled(bucketCount, 0);
    final bucketB = List<double>.filled(bucketCount, 0);
    final bucketWeight = List<double>.filled(bucketCount, 0);

    final width = image.width;
    final height = image.height;
    final stride = math.max(1, (width * height) ~/ 1024);

    for (var i = 0; i < width * height; i += stride) {
      final offset = i * 4;
      final r = data.getUint8(offset);
      final g = data.getUint8(offset + 1);
      final b = data.getUint8(offset + 2);
      final hsl = HSLColor.fromColor(Color.fromARGB(255, r, g, b));
      // Skip grays, near-blacks and near-whites: they carry no ambience.
      if (hsl.saturation < 0.12) continue;
      if (hsl.lightness < 0.05 || hsl.lightness > 0.92) continue;
      final bucket = (hsl.hue / 360 * bucketCount).floor() % bucketCount;
      final weight = hsl.saturation * (1.0 - (hsl.lightness - 0.5).abs() * 0.6);
      bucketR[bucket] += r * weight;
      bucketG[bucket] += g * weight;
      bucketB[bucket] += b * weight;
      bucketWeight[bucket] += weight;
    }

    var dominant = -1;
    for (var i = 0; i < bucketCount; i++) {
      if (bucketWeight[i] > 0 &&
          (dominant < 0 || bucketWeight[i] > bucketWeight[dominant])) {
        dominant = i;
      }
    }
    if (dominant < 0) return null;

    final primary = _grade(
      _bucketColor(dominant, bucketR, bucketG, bucketB, bucketWeight),
    );

    var runnerUp = -1;
    final dominantHue = HSLColor.fromColor(primary).hue;
    for (var i = 0; i < bucketCount; i++) {
      if (bucketWeight[i] <= 0 || i == dominant) continue;
      final hue = HSLColor.fromColor(
        _bucketColor(i, bucketR, bucketG, bucketB, bucketWeight),
      ).hue;
      final distance = (hue - dominantHue).abs();
      if (math.min(distance, 360 - distance) < 30) continue;
      if (runnerUp < 0 || bucketWeight[i] > bucketWeight[runnerUp]) {
        runnerUp = i;
      }
    }
    final secondary = runnerUp >= 0
        ? _grade(
            _bucketColor(runnerUp, bucketR, bucketG, bucketB, bucketWeight),
            saturationScale: 0.72,
          )
        : HSLColor.fromColor(primary)
              .withSaturation(
                (HSLColor.fromColor(primary).saturation * 0.55).clamp(0.0, 1.0),
              )
              .withLightness(
                (HSLColor.fromColor(primary).lightness * 0.72).clamp(0.0, 1.0),
              )
              .toColor();

    final primaryHsl = HSLColor.fromColor(primary);
    final base = HSLColor.fromAHSL(
      1.0,
      primaryHsl.hue,
      (primaryHsl.saturation * 0.55).clamp(0.18, 0.6),
      0.075,
    ).toColor();

    return AmbientPalette(primary: primary, secondary: secondary, base: base);
  }

  static Color _bucketColor(
    int bucket,
    List<double> r,
    List<double> g,
    List<double> b,
    List<double> weight,
  ) {
    final w = weight[bucket];
    return Color.fromARGB(
      255,
      (r[bucket] / w).round(),
      (g[bucket] / w).round(),
      (b[bucket] / w).round(),
    );
  }

  /// Grades an extracted color for the dark cinema canvas: boosts saturation
  /// enough to read as an ambient wash, clamps lightness so it never fights
  /// the poster content.
  static Color _grade(Color color, {double saturationScale = 1.0}) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withSaturation(
          (hsl.saturation * 1.18 * saturationScale).clamp(0.28, 0.82),
        )
        .withLightness(hsl.lightness.clamp(0.26, 0.40))
        .toColor();
  }
}
