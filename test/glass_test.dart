import 'package:embyplayer/src/app/glass.dart';
import 'package:embyplayer/src/app/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'renders VisionGlassCapsuleIsland and VisionGlassBadge correctly',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: VisionGlassCapsuleIsland(
                child: VisionGlassBadge(label: '4K HDR', icon: Icons.hd),
              ),
            ),
          ),
        ),
      );

      expect(find.text('4K HDR'), findsOneWidget);
      expect(find.byIcon(Icons.hd), findsOneWidget);
      expect(find.byType(VisionGlassCapsuleIsland), findsOneWidget);
    },
  );

  testWidgets(
    'renders GlassSurface and AppGlass.surface with BackdropFilter and curvature',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: AppGlass.surface(
                radius: AppGlass.radiusMedium,
                blur: 24,
                child: const Text('Surface Content'),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Surface Content'), findsOneWidget);
      expect(find.byType(GlassSurface), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
    },
  );

  testWidgets(
    'renders GlassSheet with top continuous curvature and optical blur',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: GlassSheet(
                blur: 24,
                child: SizedBox(
                  height: 200,
                  child: Text('Sheet Content'),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Sheet Content'), findsOneWidget);
      expect(find.byType(GlassSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(GlassSheet),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );

      final clipRRect = tester.widget<ClipRRect>(
        find.descendant(
          of: find.byType(GlassSheet),
          matching: find.byType(ClipRRect),
        ),
      );
      expect(
        clipRRect.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(AppRadius.stage)),
      );
    },
  );

  testWidgets(
    'renders GlassSheet with custom full borderRadius for modal dialogs',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: GlassSheet(
                borderRadius: AppRadius.borderStage,
                blur: 24,
                child: SizedBox(
                  width: 400,
                  height: 300,
                  child: Text('Modal Dialog Content'),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Modal Dialog Content'), findsOneWidget);
      expect(find.byType(GlassSheet), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);

      // Verify continuous rounded border and translucent wash on DecoratedBox
      final decoratedBoxes = tester.widgetList<DecoratedBox>(
        find.descendant(
          of: find.byType(GlassSheet),
          matching: find.byType(DecoratedBox),
        ),
      );
      final glassBox = decoratedBoxes.firstWhere(
        (box) => box.decoration is BoxDecoration && (box.decoration as BoxDecoration).border != null,
      );
      final decoration = glassBox.decoration as BoxDecoration;
      expect(decoration.borderRadius, AppRadius.borderStage);
      expect(decoration.border, isA<Border>());
      final border = decoration.border as Border;
      expect(border.top.width, 1.2);
      expect(border.isUniform, isTrue);
      // Ensure translucent wash allows optical background refraction
      expect(decoration.color!.a, lessThan(0.90));
    },
  );
}
