import 'package:embyplayer/src/core/presentation/ambient_palette.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(AmbientPaletteExtractor.clearForTesting);
  tearDown(AmbientPaletteExtractor.clearForTesting);

  testWidgets('falls back to glowColor when no palette is cached', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: PosterAmbientGlow(
          paletteUri: null,
          glowColor: Colors.red,
          child: SizedBox(width: 40, height: 60),
        ),
      ),
    );

    final container = tester.widget<Container>(find.byType(Container));
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.boxShadow!.first.color, Colors.red);
  });

  testWidgets('palette primary wins over glowColor once extracted', (
    tester,
  ) async {
    const palette = AmbientPalette(
      primary: Color(0xFF7A2E3F),
      secondary: Color(0xFF2E4A7A),
      base: Color(0xFF140A10),
    );
    final uri = Uri.parse('https://example.com/poster.jpg');
    AmbientPaletteExtractor.seedForTesting(uri, palette);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: PosterAmbientGlow(
          paletteUri: uri,
          glowColor: Colors.red,
          child: const SizedBox(width: 40, height: 60),
        ),
      ),
    );

    final container = tester.widget<Container>(find.byType(Container));
    final decoration = container.decoration! as BoxDecoration;
    expect(
      decoration.boxShadow!.first.color,
      palette.primary.withValues(alpha: 0.30),
    );
  });
}
