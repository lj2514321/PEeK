import 'dart:io';
import 'dart:ui' as ui;

import 'package:embyplayer/src/core/presentation/ambient_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ui.Image> _paintImage(Map<Color, double> colorBands) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  var y = 0.0;
  const total = 48.0;
  for (final entry in colorBands.entries) {
    final height = total * entry.value;
    canvas.drawRect(
      Rect.fromLTWH(0, y, total, height),
      Paint()..color = entry.key,
    );
    y += height;
  }
  // Fill any remainder with the last color to avoid transparent pixels.
  if (y < total && colorBands.isNotEmpty) {
    canvas.drawRect(
      Rect.fromLTWH(0, y, total, total - y),
      Paint()..color = colorBands.keys.last,
    );
  }
  final image = await recorder.endRecording().toImage(48, 48);
  addTearDown(image.dispose);
  return image;
}

double _hueDistance(double a, double b) {
  final d = (a - b).abs();
  return d > 180 ? 360 - d : d;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('extracts dominant hue and grades it for the cinema canvas', () async {
    final image = await _paintImage({const Color(0xFFB4283C): 1.0});

    final palette = await AmbientPaletteExtractor.derive(image);

    expect(palette, isNotNull);
    final primaryHsl = HSLColor.fromColor(palette!.primary);
    expect(_hueDistance(primaryHsl.hue, 352), lessThan(20));
    expect(primaryHsl.saturation, greaterThanOrEqualTo(0.28));
    expect(primaryHsl.lightness, inInclusiveRange(0.26, 0.40));
    // Base stop must stay a deep near-black tinted with the primary hue.
    final baseHsl = HSLColor.fromColor(palette.base);
    expect(baseHsl.lightness, lessThan(0.12));
    expect(palette.gradient, hasLength(3));
  });

  test('picks a secondary hue at least 30 degrees away', () async {
    final image = await _paintImage({
      const Color(0xFFB4283C): 0.7,
      const Color(0xFF2855B4): 0.3,
    });

    final palette = await AmbientPaletteExtractor.derive(image);

    expect(palette, isNotNull);
    final primaryHue = HSLColor.fromColor(palette!.primary).hue;
    final secondaryHue = HSLColor.fromColor(palette.secondary).hue;
    expect(_hueDistance(primaryHue, secondaryHue), greaterThanOrEqualTo(30));
    expect(_hueDistance(secondaryHue, 222), lessThan(25));
  });

  test('returns null for artwork without any saturated pixels', () async {
    final image = await _paintImage({const Color(0xFF4A4A4A): 1.0});

    final palette = await AmbientPaletteExtractor.derive(image);

    expect(palette, isNull);
  });

  test(
    'persists palettes to disk with token-stripped keys and reloads on startup',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'ambient_palette_persist_',
      );
      AmbientPaletteExtractor.clearForTesting();
      AmbientPaletteExtractor.debugOverrideDirectory = tempDir;
      addTearDown(() async {
        AmbientPaletteExtractor.clearForTesting();
        AmbientPaletteExtractor.debugOverrideDirectory = null;
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      const palette = AmbientPalette(
        primary: Color(0xFF8C2D42),
        secondary: Color(0xFF2855B4),
        base: Color(0xFF14080D),
      );
      final seededUri = Uri.parse(
        'http://192.168.1.10:8096/Items/movie-1/Images/Backdrop?tag=abc&api_key=secretA',
      );
      AmbientPaletteExtractor.seedForTesting(seededUri, palette);
      await AmbientPaletteExtractor.flushPersistenceForTesting();

      AmbientPaletteExtractor.clearForTesting();
      expect(AmbientPaletteExtractor.peek(seededUri), isNull);

      await AmbientPaletteExtractor.loadPersistedCache();
      final reloadedUri = Uri.parse(
        'http://192.168.1.10:8096/Items/movie-1/Images/Backdrop?tag=abc&api_key=secretB',
      );
      expect(AmbientPaletteExtractor.peek(reloadedUri), palette);
    },
  );
}
