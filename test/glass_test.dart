import 'package:embyplayer/src/app/glass.dart';
import 'package:embyplayer/src/app/theme.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
                child: SizedBox(height: 200, child: Text('Sheet Content')),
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
        (box) =>
            box.decoration is BoxDecoration &&
            (box.decoration as BoxDecoration).border != null,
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

  testWidgets(
    'LiquidGlassRim renders specular rim and VisionGlassCapsuleIsland toggles optical BackdropFilter',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: VisionGlassCapsuleIsland(
                enableBlur: false,
                child: Text('Paused Blur Island'),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(LiquidGlassRim), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: VisionGlassCapsuleIsland(
                enableBlur: true,
                pauseBlurDuringTransition: false,
                child: Text('Active Blur Island'),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(LiquidGlassRim), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
    },
  );

  testWidgets(
    'VisionGlassCapsuleIsland and GlassSurface keep interiors clear via LiquidGlassShadow and translucent meniscus core',
    (tester) async {
      final meniscus = AppGlass.liquidMeniscusGradient(elevated: true);
      expect(meniscus.colors[2].a, lessThan(0.35));

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                VisionGlassCapsuleIsland(
                  pauseBlurDuringTransition: false,
                  child: Text('Island'),
                ),
                GlassSurface(child: Text('Surface')),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(LiquidGlassShadow), findsNWidgets(2));
      for (final type in const [VisionGlassCapsuleIsland, GlassSurface]) {
        final boxes = tester.widgetList<DecoratedBox>(
          find.descendant(
            of: find.byType(type),
            matching: find.byType(DecoratedBox),
          ),
        );
        for (final box in boxes) {
          final dec = box.decoration;
          if (dec is BoxDecoration && dec.boxShadow != null) {
            for (final shadow in dec.boxShadow!) {
              expect(shadow.blurStyle, isNot(BlurStyle.normal));
            }
          }
        }
      }
    },
  );

  testWidgets(
    'in-page glass drops its backdrop blur while the page animates as a whole',
    (tester) async {
      addTearDown(PeekSharedFlight.resetContentMotionForTesting);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: VisionGlassCapsuleIsland(child: Text('Island')),
            ),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsOneWidget);

      PeekSharedFlight.beginContentMotion();
      await tester.pump();

      expect(
        find.byType(BackdropFilter),
        findsNothing,
        reason:
            'a page inside the tab stack opacity layer cannot show a backdrop '
            'blur, so it must not rasterize one',
      );
      expect(find.text('Island'), findsOneWidget);
      expect(find.byType(LiquidGlassRim), findsOneWidget);

      PeekSharedFlight.endContentMotion();
      await tester.pump();
      expect(find.byType(BackdropFilter), findsOneWidget);
    },
  );

  testWidgets('glass that opts out keeps its backdrop blur during motion', (
    tester,
  ) async {
    addTearDown(PeekSharedFlight.resetContentMotionForTesting);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: VisionGlassCapsuleIsland(
              pauseBlurDuringTransition: false,
              child: Text('Pinned'),
            ),
          ),
        ),
      ),
    );

    PeekSharedFlight.beginContentMotion();
    await tester.pump();
    expect(find.byType(BackdropFilter), findsOneWidget);

    PeekSharedFlight.endContentMotion();
    await tester.pump();
    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets(
    'AppGlass.liquidFilter caches ImageFilter instances and PeekGlassBlurGate joins BackdropGroup',
    (tester) async {
      expect(
        identical(
          AppGlass.liquidFilter(AppGlass.blurPanel),
          AppGlass.liquidFilter(AppGlass.blurPanel),
        ),
        isTrue,
      );

      final groupKey = BackdropKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BackdropGroup(
              backdropKey: groupKey,
              child: PeekGlassBlurGate(
                filter: AppGlass.liquidFilter(AppGlass.blurPanel),
                pause: false,
              ),
            ),
          ),
        ),
      );

      final renderBackdrop = tester.renderObject<RenderBackdropFilter>(
        find.byType(BackdropFilter),
      );
      expect(renderBackdrop.backdropKey, same(groupKey));
    },
  );

  testWidgets(
    'PeekChromeBlurGate pauses during route and content motion, respects paused flag, and restores',
    (tester) async {
      addTearDown(PeekSharedFlight.resetContentMotionForTesting);
      final groupKey = BackdropKey();

      Widget buildGate({required bool paused}) => MaterialApp(
        home: Scaffold(
          body: PeekChromeBlurGate(
            filter: AppGlass.liquidFilter(AppGlass.blurImmersive),
            paused: paused,
            backdropGroupKey: groupKey,
          ),
        ),
      );

      await tester.pumpWidget(buildGate(paused: false));
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(
        tester
            .renderObject<RenderBackdropFilter>(find.byType(BackdropFilter))
            .backdropKey,
        same(groupKey),
      );

      PeekSharedFlight.beginRouteTransition();
      addTearDown(() {
        while (PeekSharedFlight.routeTransitionActive.value) {
          PeekSharedFlight.endRouteTransition();
        }
      });
      await tester.pump();
      expect(find.byType(BackdropFilter), findsNothing);

      PeekSharedFlight.endRouteTransition();
      await tester.pump();
      expect(find.byType(BackdropFilter), findsOneWidget);

      PeekSharedFlight.beginContentMotion();
      await tester.pump();
      expect(find.byType(BackdropFilter), findsNothing);

      PeekSharedFlight.endContentMotion();
      await tester.pump();
      expect(find.byType(BackdropFilter), findsOneWidget);

      await tester.pumpWidget(buildGate(paused: true));
      await tester.pump();
      expect(find.byType(BackdropFilter), findsNothing);

      await tester.pumpWidget(buildGate(paused: false));
      await tester.pump();
      expect(find.byType(BackdropFilter), findsOneWidget);
    },
  );
}
