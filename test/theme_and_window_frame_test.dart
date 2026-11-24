import 'package:embyplayer/src/app/app.dart';
import 'package:embyplayer/src/app/glass.dart';
import 'package:embyplayer/src/app/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('M1: Design Token & Theme Standardization', () {
    test('AppColors spotlight gold matches MASTER.md specification', () {
      expect(AppColors.canvas, const Color(0xFF0A0F1D));
      expect(AppColors.surfaceLow, const Color(0x1FFFFFFF));
      expect(AppColors.surface, const Color(0x29FFFFFF));
      expect(AppColors.surfaceHigh, const Color(0x38FFFFFF));
      expect(AppColors.outline, const Color(0x47FFFFFF));
      expect(AppColors.spotlight, const Color(0xFFE2BD72));
      expect(AppColors.spotlightLight, const Color(0xFFFFD27D));
      expect(AppColors.onSpotlight, const Color(0xFF19140B));
      expect(AppColors.highlightWhite, const Color(0xFFFFFFFF));
      expect(AppColors.sky, const Color(0xFF7DD3FC));
      expect(AppColors.warningAmber, const Color(0xFFF59E0B));
      expect(AppColors.warningAmberLight, const Color(0xFFFBBF24));
      expect(AppColors.ratingGold, const Color(0xFFFFB800));
      expect(AppColors.glowBlue, const Color(0xFF4A90E2));
      expect(AppColors.success, const Color(0xFF34D399));
      expect(AppColors.error, const Color(0xFFFB7185));
    });

    test('AppRadius provides complete 7-tier radius tokens hierarchy', () {
      expect(AppRadius.button, 10.0);
      expect(AppRadius.input, 12.0);
      expect(AppRadius.menu, 14.0);
      expect(AppRadius.card, 16.0);
      expect(AppRadius.miniPlayer, 18.0);
      expect(AppRadius.stage, 24.0);
      expect(AppRadius.capsule, 28.0);

      expect(AppRadius.borderButton, BorderRadius.circular(10.0));
      expect(AppRadius.borderInput, BorderRadius.circular(12.0));
      expect(AppRadius.borderMenu, BorderRadius.circular(14.0));
      expect(AppRadius.borderCard, BorderRadius.circular(16.0));
      expect(AppRadius.borderMiniPlayer, BorderRadius.circular(18.0));
      expect(AppRadius.borderStage, BorderRadius.circular(24.0));
      expect(AppRadius.borderCapsule, BorderRadius.circular(28.0));
    });

    test('AppTheme.dark applies 7-tier radius tokens to component themes', () {
      final theme = AppTheme.dark();

      // Primary color scheme
      expect(theme.colorScheme.primary, AppColors.spotlight);
      expect(theme.colorScheme.onPrimary, AppColors.onSpotlight);

      // Buttons use button radius (10.0)
      final filledShape = theme.filledButtonTheme.style?.shape?.resolve({});
      expect(filledShape, isA<RoundedRectangleBorder>());
      expect(
        (filledShape as RoundedRectangleBorder).borderRadius,
        AppRadius.borderButton,
      );

      // Inputs use input radius (12.0)
      final inputBorder = theme.inputDecorationTheme.border;
      expect(inputBorder, isA<OutlineInputBorder>());
      expect(
        (inputBorder as OutlineInputBorder).borderRadius,
        AppRadius.borderInput,
      );

      // Menus use menu radius (14.0)
      final menuShape = theme.popupMenuTheme.shape;
      expect(menuShape, isA<RoundedRectangleBorder>());
      expect(
        (menuShape as RoundedRectangleBorder).borderRadius,
        AppRadius.borderMenu,
      );

      // Dialogs use stage radius (24.0)
      final dialogShape = theme.dialogTheme.shape;
      expect(dialogShape, isA<RoundedRectangleBorder>());
      expect(
        (dialogShape as RoundedRectangleBorder).borderRadius,
        AppRadius.borderStage,
      );

      // Cards use card radius (16.0)
      final cardShape = theme.cardTheme.shape;
      expect(cardShape, isA<RoundedRectangleBorder>());
      expect(
        (cardShape as RoundedRectangleBorder).borderRadius,
        AppRadius.borderCard,
      );
    });

    test(
      'AppGlass radius and blur tier tokens map to design specification',
      () {
        expect(AppGlass.radiusSmall, AppRadius.card); // 16.0
        expect(AppGlass.radiusMedium, AppRadius.stage); // 24.0
        expect(AppGlass.radiusLarge, AppRadius.capsule); // 28.0

        expect(AppGlass.blurVeil, 10.0);
        expect(AppGlass.blurMini, 12.0);
        expect(AppGlass.blurPanel, 24.0);
        expect(AppGlass.blurImmersive, 38.0);
      },
    );
  });

  group('M2: WindowsWindowFrame Window Boundary Governance', () {
    testWidgets(
      'in windowed mode (forceSquare: false), renders ClipRRect with AppRadius.borderRadius and specular border',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: WindowsWindowFrame(
                forceSquare: false,
                child: SizedBox(
                  key: ValueKey('test-frame-content'),
                  width: 800,
                  height: 600,
                ),
              ),
            ),
          ),
        );

        final frameClipFinder = find.ancestor(
          of: find.byKey(const ValueKey('test-frame-content')),
          matching: find.byType(ClipRRect),
        );
        expect(frameClipFinder, findsWidgets);
        final clip = tester.widget<ClipRRect>(frameClipFinder.first);
        expect(clip.borderRadius, AppRadius.borderRadius);

        final decoratedBoxes = tester.widgetList<DecoratedBox>(
          find.byType(DecoratedBox),
        );
        final frameBorderBox = decoratedBoxes.firstWhere(
          (box) =>
              box.decoration is BoxDecoration &&
              (box.decoration as BoxDecoration).border != null,
        );
        final boxDec = frameBorderBox.decoration as BoxDecoration;
        expect(boxDec.borderRadius, AppRadius.borderRadius);
        expect(boxDec.border?.top.width, 1.0);
      },
    );

    testWidgets(
      'when maximized or snapped (forceSquare: true), bypasses ClipRRect and specular border for native Windows 11 edges',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: WindowsWindowFrame(
                forceSquare: true,
                child: SizedBox(
                  key: ValueKey('test-frame-content'),
                  width: 800,
                  height: 600,
                ),
              ),
            ),
          ),
        );

        // Root window frame must NOT wrap test content with ClipRRect
        expect(
          find.ancestor(
            of: find.byKey(const ValueKey('test-frame-content')),
            matching: find.byType(ClipRRect),
          ),
          findsNothing,
        );

        // Nor should it render the simulated white foreground border
        final decoratedBoxes = tester.widgetList<DecoratedBox>(
          find.byType(DecoratedBox),
        );
        final hasSimulatedBorder = decoratedBoxes.any(
          (box) =>
              box.decoration is BoxDecoration &&
              (box.decoration as BoxDecoration).border?.top.color ==
                  Colors.white.withValues(alpha: 0.16),
        );
        expect(hasSimulatedBorder, isFalse);
      },
    );

    testWidgets(
      'WindowsWindowFrameState dynamically updates square governance on WindowListener events',
      (tester) async {
        final key = GlobalKey<WindowsWindowFrameState>();
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: WindowsWindowFrame(
                key: key,
                child: const SizedBox(width: 800, height: 600),
              ),
            ),
          ),
        );

        final state = key.currentState!;
        expect(state.isSquare, isFalse);

        // Simulate maximize event from Windows DWM
        state.onWindowMaximize();
        await tester.pump();
        expect(state.isSquare, isTrue);

        // Simulate restore from maximized
        state.onWindowUnmaximize();
        await tester.pump();
        expect(state.isSquare, isFalse);

        // Simulate snap/dock event from Windows 11 Aero Snap
        state.onWindowDocked();
        await tester.pump();
        expect(state.isSquare, isTrue);

        // Simulate undock event
        state.onWindowUndocked();
        await tester.pump();
        expect(state.isSquare, isFalse);

        // Simulate enter full screen
        state.onWindowEnterFullScreen();
        await tester.pump();
        expect(state.isSquare, isTrue);
      },
    );
  });
}
