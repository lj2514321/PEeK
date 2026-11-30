import 'dart:io';

import 'package:flutter/material.dart';

abstract final class AppColors {
  static const canvas = Color(0xFF0A0F1D);
  static const canvasLift = Color(0xFF16223C);
  static const surfaceLow = Color(0x1FFFFFFF);
  static const surface = Color(0x29FFFFFF);
  static const surfaceHigh = Color(0x38FFFFFF);
  static const glassSurface = Color(0x24FFFFFF);
  static const glassStrong = Color(0x36FFFFFF);
  static const glassSelected = Color(0x47FFFFFF);
  static const outline = Color(0x47FFFFFF);

  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xD9FFFFFF);
  static const textTertiary = Color(0xA6FFFFFF);

  /// Spotlight Gold: #E2BD72 / #FFD27D (MASTER.md: primary CTA, active playback rail)
  static const spotlight = Color(0xFFE2BD72);
  static const spotlightLight = Color(0xFFFFD27D);
  static const onSpotlight = Color(0xFF19140B);
  static const highlightWhite = Color(0xFFFFFFFF);
  static const sky = Color(0xFF7DD3FC);
  static const cyan = Color(0xFF38BDF8);
  static const cyanLight = Color(0xFFBAE6FD);
  static const accentBlue = Color(0xFF60A5FA);
  static const glowBlue = Color(0xFF4A90E2);
  static const ratingGold = Color(0xFFFFB800);
  static const warningAmber = Color(0xFFF59E0B);
  static const warningAmberLight = Color(0xFFFBBF24);
  static const violet = Color(0xFFA78BFA);
  static const bangumiAccent = Color(0xFFF09199);
  static const favoriteRose = Color(0xFFFF6B8A);
  static const vignette = Color(0xFF080B12);
  static const overlayDark = Color(0xFF0D1018);
  static const diagnosticsSurface = Color(0xFF111520);
  static const searchPanelSurface = Color(0xFF121A2E);
  static const playerChromeScrim = Color(0xFF070810);
  static const success = Color(0xFF34D399);
  static const error = Color(0xFFFB7185);
}

/// 全局统一圆角常量（默认 Capsule / Stadium 28.0）
const double kAppCornerRadius = 28.0;

/// 7-Tier Radius Hierarchy established from MASTER.md:
/// Button: 10px, Input: 12px, Menu: 14px, Card: 16px, MiniPlayer: 18px, Stage: 24px, Capsule: 28px
/// Plus sub-button micro/badge tokens (6px / 8px) for compact status tags.
abstract final class AppRadius {
  // Micro / badge & 7-tier radius scalar tokens
  static const double micro = 6.0;
  static const double badge = 8.0;
  static const double button = 10.0;
  static const double input = 12.0;
  static const double menu = 14.0;
  static const double card = 16.0;
  static const double miniPlayer = 18.0;
  static const double stage = 24.0;
  static const double capsule = 28.0;

  // Hierarchical Radius tokens
  static const Radius radiusMicro = Radius.circular(micro);
  static const Radius radiusBadge = Radius.circular(badge);
  static const Radius radiusButton = Radius.circular(button);
  static const Radius radiusInput = Radius.circular(input);
  static const Radius radiusMenu = Radius.circular(menu);
  static const Radius radiusCard = Radius.circular(card);
  static const Radius radiusMiniPlayer = Radius.circular(miniPlayer);
  static const Radius radiusStage = Radius.circular(stage);
  static const Radius radiusCapsule = Radius.circular(capsule);

  // Hierarchical BorderRadius tokens
  static const BorderRadius borderMicro = BorderRadius.all(radiusMicro);
  static const BorderRadius borderBadge = BorderRadius.all(radiusBadge);
  static const BorderRadius borderButton = BorderRadius.all(radiusButton);
  static const BorderRadius borderInput = BorderRadius.all(radiusInput);
  static const BorderRadius borderMenu = BorderRadius.all(radiusMenu);
  static const BorderRadius borderCard = BorderRadius.all(radiusCard);
  static const BorderRadius borderMiniPlayer = BorderRadius.all(
    radiusMiniPlayer,
  );
  static const BorderRadius borderStage = BorderRadius.all(radiusStage);
  static const BorderRadius borderCapsule = BorderRadius.all(radiusCapsule);

  // Hierarchical RoundedRectangleBorder shapes
  static const RoundedRectangleBorder shapeButton = RoundedRectangleBorder(
    borderRadius: borderButton,
  );
  static const RoundedRectangleBorder shapeInput = RoundedRectangleBorder(
    borderRadius: borderInput,
  );
  static const RoundedRectangleBorder shapeMenu = RoundedRectangleBorder(
    borderRadius: borderMenu,
  );
  static const RoundedRectangleBorder shapeCard = RoundedRectangleBorder(
    borderRadius: borderCard,
  );
  static const RoundedRectangleBorder shapeMiniPlayer = RoundedRectangleBorder(
    borderRadius: borderMiniPlayer,
  );
  static const RoundedRectangleBorder shapeStage = RoundedRectangleBorder(
    borderRadius: borderStage,
  );
  static const RoundedRectangleBorder shapeCapsule = RoundedRectangleBorder(
    borderRadius: borderCapsule,
  );

  /// Backward compatible constants (default Capsule 28.0)
  static const double value = capsule;
  static const Radius circular = radiusCapsule;
  static const BorderRadius borderRadius = borderCapsule;
  static const RoundedRectangleBorder shape = shapeCapsule;
}

/// Numeric text helpers: tabular figures keep stats, counters and timecodes
/// from jittering horizontally as digits change (Linear/Notion-style polish).
abstract final class AppTextStyles {
  static TextStyle tabular(TextStyle base) =>
      base.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}

abstract final class AppMotion {
  static const fast = Duration(milliseconds: 180);
  static const standard = Duration(milliseconds: 240);
  static const slow = Duration(milliseconds: 320);
  static const spatial = Duration(milliseconds: 360);
  static const spatialReverse = Duration(milliseconds: 260);

  static const enterCurve = Curves.easeOutCubic;
  static const exitCurve = Curves.easeInCubic;

  static bool? debugOverrideIsTest;
  static bool get isTest =>
      debugOverrideIsTest ?? Platform.environment.containsKey('FLUTTER_TEST');

  static Duration responsive(BuildContext context, Duration duration) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
  }
}

class PeekPageTransitionsBuilder extends PageTransitionsBuilder {
  const PeekPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T>? route,
    BuildContext? context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (context != null && MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    return _PeekThemePageTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }
}

class _PeekThemePageTransition extends StatefulWidget {
  const _PeekThemePageTransition({
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  @override
  State<_PeekThemePageTransition> createState() =>
      _PeekThemePageTransitionState();
}

class _PeekThemePageTransitionState extends State<_PeekThemePageTransition> {
  late CurvedAnimation _enterCurved;
  late CurvedAnimation _fadeCurved;
  late CurvedAnimation _exitCurved;

  @override
  void initState() {
    super.initState();
    _initAnimations();
  }

  void _initAnimations() {
    _enterCurved = CurvedAnimation(
      parent: widget.animation,
      curve: const Cubic(0.22, 0.84, 0.26, 1.0),
      reverseCurve: Curves.easeInCubic,
    );
    _fadeCurved = CurvedAnimation(
      parent: widget.animation,
      curve: const Interval(0.0, 0.72, curve: Curves.easeOutCubic),
      reverseCurve: Curves.easeInQuad,
    );
    _exitCurved = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: const Cubic(0.24, 0.08, 0.22, 1.0),
      reverseCurve: const Cubic(0.22, 0.84, 0.26, 1.0),
    );
  }

  void _disposeAnimations() {
    _enterCurved.dispose();
    _fadeCurved.dispose();
    _exitCurved.dispose();
  }

  @override
  void didUpdateWidget(_PeekThemePageTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation ||
        oldWidget.secondaryAnimation != widget.secondaryAnimation) {
      _disposeAnimations();
      _initAnimations();
    }
  }

  @override
  void dispose() {
    _disposeAnimations();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = ScaleTransition(
      scale: Tween<double>(begin: 1.0, end: 0.935).animate(_exitCurved),
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.0, 0.048),
          end: Offset.zero,
        ).animate(_enterCurved),
        child: FadeTransition(
          opacity: _fadeCurved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.925, end: 1.0).animate(_enterCurved),
            child: RepaintBoundary(child: widget.child),
          ),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _exitCurved,
      builder: (context, child) {
        final secVal = _exitCurved.value;
        // Keep a single persistent Stack wrapper so underlying route children
        // are never unmounted/remounted when secondaryAnimation crosses 0.
        return Stack(
          fit: StackFit.expand,
          children: [
            child!,
            if (secVal > 0.001)
              IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(
                    alpha: (secVal * 0.42).clamp(0.0, 1.0),
                  ),
                ),
              ),
          ],
        );
      },
      child: page,
    );
  }
}

abstract final class AppTheme {
  static ThemeData dark() {
    const colorScheme = ColorScheme.dark(
      primary: AppColors.spotlight,
      onPrimary: AppColors.onSpotlight,
      secondary: AppColors.sky,
      onSecondary: AppColors.textPrimary,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      error: AppColors.error,
      onError: AppColors.canvas,
      outline: AppColors.outline,
    );

    final baseTextTheme =
        Typography.material2021(platform: TargetPlatform.windows).white.apply(
          fontFamily: 'Segoe UI Variable Text',
          fontFamilyFallback: const ['Microsoft YaHei UI', 'sans-serif'],
          bodyColor: AppColors.textPrimary,
          displayColor: AppColors.textPrimary,
        );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.canvas,
      canvasColor: AppColors.canvas,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.windows: PeekPageTransitionsBuilder(),
          TargetPlatform.android: PeekPageTransitionsBuilder(),
          TargetPlatform.iOS: PeekPageTransitionsBuilder(),
          TargetPlatform.macOS: PeekPageTransitionsBuilder(),
          TargetPlatform.linux: PeekPageTransitionsBuilder(),
        },
      ),
      focusColor: Colors.white.withValues(alpha: 0.22),
      hoverColor: Colors.white.withValues(alpha: 0.08),
      splashColor: Colors.white.withValues(alpha: 0.12),
      textTheme: baseTextTheme.copyWith(
        displayLarge: baseTextTheme.displayLarge?.copyWith(
          fontFamily: 'Segoe UI Variable Display',
          fontFamilyFallback: const ['Microsoft YaHei UI', 'sans-serif'],
          fontSize: 48,
          height: 1.08,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.4,
        ),
        headlineMedium: baseTextTheme.headlineMedium?.copyWith(
          fontFamily: 'Segoe UI Variable Display',
          fontFamilyFallback: const ['Microsoft YaHei UI', 'sans-serif'],
          fontSize: 28,
          height: 1.2,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
        ),
        headlineSmall: baseTextTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleLarge: baseTextTheme.titleLarge?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: baseTextTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: baseTextTheme.bodyLarge?.copyWith(
          fontSize: 16,
          height: 1.58,
          color: AppColors.textSecondary,
        ),
        bodyMedium: baseTextTheme.bodyMedium?.copyWith(
          fontSize: 14,
          height: 1.5,
          color: AppColors.textSecondary,
        ),
        labelSmall: baseTextTheme.labelSmall?.copyWith(
          fontFamily: 'Cascadia Mono',
          fontFamilyFallback: const ['Consolas', 'monospace'],
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.15,
          color: AppColors.textTertiary,
        ),
      ),
      dividerColor: Colors.white.withValues(alpha: 0.18),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.12),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        labelStyle: const TextStyle(color: AppColors.textSecondary),
        hintStyle: const TextStyle(color: AppColors.textTertiary),
        prefixIconColor: AppColors.textSecondary,
        suffixIconColor: AppColors.textSecondary,
        border: OutlineInputBorder(
          borderRadius: AppRadius.borderInput,
          borderSide: BorderSide(
            color: Colors.white.withValues(alpha: 0.28),
            width: 1.1,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.borderInput,
          borderSide: BorderSide(
            color: Colors.white.withValues(alpha: 0.28),
            width: 1.1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.borderInput,
          borderSide: const BorderSide(color: AppColors.spotlight, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.borderInput,
          borderSide: const BorderSide(color: AppColors.error, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
          foregroundColor: AppColors.onSpotlight,
          backgroundColor: AppColors.spotlight,
          disabledBackgroundColor: Colors.white.withValues(alpha: 0.18),
          disabledForegroundColor: AppColors.textTertiary,
          shape: AppRadius.shapeButton,
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          foregroundColor: AppColors.textPrimary,
          backgroundColor: Colors.white.withValues(alpha: 0.14),
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.34),
            width: 1.1,
          ),
          shape: AppRadius.shapeButton,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: AppColors.textSecondary,
          shape: AppRadius.shapeButton,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
          foregroundColor: AppColors.textPrimary,
          shape: AppRadius.shapeButton,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white.withValues(alpha: 0.12),
        selectedColor: Colors.white.withValues(alpha: 0.30),
        disabledColor: Colors.white.withValues(alpha: 0.06),
        labelStyle: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
        checkmarkColor: Colors.white,
        side: BorderSide(
          color: Colors.white.withValues(alpha: 0.28),
          width: 1.0,
        ),
        shape: AppRadius.shapeButton,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: const Color(0xE6162038),
        surfaceTintColor: Colors.transparent,
        elevation: 20,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.borderMenu,
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.32),
            width: 1.2,
          ),
        ),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: AppColors.glassSelected,
        indicatorShape: AppRadius.shapeCapsule,
        selectedIconTheme: IconThemeData(color: Colors.white, size: 23),
        unselectedIconTheme: IconThemeData(
          color: AppColors.textTertiary,
          size: 22,
        ),
        selectedLabelTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: AppColors.textTertiary,
          fontWeight: FontWeight.w500,
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        height: 72,
        backgroundColor: Colors.transparent,
        indicatorColor: AppColors.glassSelected,
        indicatorShape: AppRadius.shapeCapsule,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xE6151F36),
        surfaceTintColor: Colors.transparent,
        elevation: 28,
        shadowColor: Colors.black.withValues(alpha: 0.55),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.borderStage,
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.34),
            width: 1.2,
          ),
        ),
        titleTextStyle: baseTextTheme.headlineSmall?.copyWith(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xEB141E34),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalBarrierColor: Colors.black54,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: AppRadius.radiusStage),
          side: BorderSide.none,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        width: 360,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        backgroundColor: const Color(0xDE283347),
        contentTextStyle: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        elevation: 20,
        showCloseIcon: true,
        closeIconColor: AppColors.textSecondary,
        actionTextColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.borderMenu,
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.42),
            width: 1.2,
          ),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        textStyle: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        decoration: BoxDecoration(
          color: const Color(0xE0283347),
          borderRadius: AppRadius.borderMenu,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.36),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.32),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.spotlight,
      ),
      cardTheme: CardThemeData(
        color: AppColors.glassSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.borderCard,
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.28),
            width: 1.1,
          ),
        ),
      ),
    );
  }
}
