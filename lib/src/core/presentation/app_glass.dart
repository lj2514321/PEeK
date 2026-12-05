import 'dart:async';
import 'dart:ui';

import 'package:embyplayer/src/core/presentation/ambient_palette.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_anchor_transition.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:flutter/material.dart';

@immutable
class SpatialAmbientState {
  const SpatialAmbientState({
    this.itemId,
    this.imageUri,
    this.imageHeaders = const {},
    this.paletteSeed = 0,
  });

  final String? itemId;
  final Uri? imageUri;
  final Map<String, String> imageHeaders;
  final int paletteSeed;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SpatialAmbientState &&
        other.itemId == itemId &&
        other.imageUri == imageUri &&
        other.paletteSeed == paletteSeed;
  }

  @override
  int get hashCode => Object.hash(itemId, imageUri, paletteSeed);
}

class SpatialAmbientController extends ValueNotifier<SpatialAmbientState> {
  SpatialAmbientController._() : super(const SpatialAmbientState());

  static final SpatialAmbientController instance = SpatialAmbientController._();

  void update({
    String? itemId,
    Uri? imageUri,
    Map<String, String> imageHeaders = const {},
    int paletteSeed = 0,
  }) {
    final next = SpatialAmbientState(
      itemId: itemId,
      imageUri: imageUri,
      imageHeaders: imageHeaders,
      paletteSeed: paletteSeed,
    );
    if (value != next) {
      value = next;
    }
  }
}

class AmbientBackdropScope extends InheritedWidget {
  const AmbientBackdropScope({super.key, required super.child});

  static bool hasAncestor(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AmbientBackdropScope>() !=
        null;
  }

  @override
  bool updateShouldNotify(covariant AmbientBackdropScope oldWidget) => false;
}

abstract final class AppGlass {
  static const radiusSmall = AppRadius.card;
  static const radiusMedium = AppRadius.stage;
  static const radiusLarge = AppRadius.capsule;

  static const double blurVeil = 10;
  static const double blurMini = 12;
  static const double blurPanel = 24;
  static const double blurImmersive = 38;

  static final Map<int, ImageFilter> _liquidFilterCache = <int, ImageFilter>{};

  /// Tuned optical Gaussian refraction without a second full-resolution
  /// ColorFilter offscreen pass on Windows Skia/ANGLE.
  static ImageFilter liquidFilter(double blur) {
    final sigma = (blur * 0.36).clamp(6.0, 12.0);
    final key = (sigma * 10).round();
    return _liquidFilterCache.putIfAbsent(
      key,
      () => ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: TileMode.clamp,
      ),
    );
  }

  /// Vertical curved meniscus sheen layered over an ultra-sheer optical tint.
  ///
  /// Keeps the middle glass body crystal clear while catching a crisp top
  /// specular crown and subtle lower caustic bounce.
  static LinearGradient liquidMeniscusGradient({
    Color? tint,
    bool elevated = false,
    bool selected = false,
    double intensity = 1.0,
    double? topSheenOpacity,
    double? bottomSheenOpacity,
  }) {
    final baseTint =
        tint ??
        AppColors.canvas.withValues(
          alpha: selected ? 0.08 : (elevated ? 0.10 : 0.08),
        );
    final top =
        (topSheenOpacity ?? (selected ? 0.34 : (elevated ? 0.28 : 0.22))) *
        intensity;
    final upper = (selected ? 0.14 : 0.11) * intensity;
    final core = (selected ? 0.09 : 0.06) * intensity;
    final lower = (selected ? 0.10 : 0.08) * intensity;
    final caustic =
        (bottomSheenOpacity ?? (selected ? 0.20 : (elevated ? 0.18 : 0.14))) *
        intensity;
    Color layer(double alpha) => Color.alphaBlend(
      Colors.white.withValues(alpha: alpha.clamp(0.0, 1.0)),
      baseTint,
    );
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: const [0.0, 0.18, 0.50, 0.86, 1.0],
      colors: [
        layer(top),
        layer(upper),
        layer(core),
        layer(lower),
        layer(caustic),
      ],
    );
  }

  /// Outer-only contact + floating drop shadows so BoxDecoration surfaces do
  /// not paint dark shadow fill across their own glass interiors.
  static List<BoxShadow> liquidShadows({
    bool elevated = true,
    bool selected = false,
    Color? glowColor,
  }) {
    return [
      if (glowColor != null)
        BoxShadow(
          color: glowColor,
          blurRadius: 18,
          spreadRadius: 0,
          blurStyle: BlurStyle.outer,
        )
      else if (selected)
        BoxShadow(
          color: AppColors.spotlight.withValues(alpha: 0.16),
          blurRadius: 18,
          blurStyle: BlurStyle.outer,
        ),
      BoxShadow(
        color: Colors.black.withValues(alpha: elevated ? 0.40 : 0.24),
        blurRadius: elevated ? 20 : 14,
        offset: Offset(0, elevated ? 8 : 5),
        blurStyle: BlurStyle.outer,
      ),
    ];
  }

  /// Convenience factory for a GlassSurface widget
  static Widget surface({
    Key? key,
    required Widget child,
    EdgeInsetsGeometry? padding,
    double radius = AppGlass.radiusMedium,
    double blur = AppGlass.blurPanel,
    Color? tint,
    bool elevated = false,
    bool selected = false,
    Clip clipBehavior = Clip.antiAlias,
  }) {
    return GlassSurface(
      key: key,
      padding: padding,
      radius: radius,
      blur: blur,
      tint: tint,
      elevated: elevated,
      selected: selected,
      clipBehavior: clipBehavior,
      child: child,
    );
  }

  static BoxDecoration decoration({
    double radius = AppRadius.value,
    Color? tint,
    bool elevated = false,
    bool selected = false,
  }) {
    final borderAlpha = selected ? 0.58 : (elevated ? 0.34 : 0.24);
    final borderColor = selected ? AppColors.spotlight : Colors.white;

    return BoxDecoration(
      gradient: liquidMeniscusGradient(
        tint:
            tint ?? AppColors.canvas.withValues(alpha: elevated ? 0.28 : 0.22),
        elevated: elevated,
        selected: selected,
      ),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: borderColor.withValues(alpha: borderAlpha),
        width: 1.15,
      ),
      boxShadow: liquidShadows(elevated: elevated, selected: selected),
    );
  }

  static BoxDecoration visionOSDecoration({
    double radius = AppRadius.value,
    Color? tint,
    bool elevated = true,
    Color? glowColor,
    double borderOpacity = 0.32,
    double topSheenOpacity = 0.18,
    double bottomSheenOpacity = 0.06,
  }) {
    return BoxDecoration(
      gradient: liquidMeniscusGradient(
        tint:
            tint ?? AppColors.canvas.withValues(alpha: elevated ? 0.28 : 0.22),
        elevated: elevated,
        topSheenOpacity: topSheenOpacity,
        bottomSheenOpacity: bottomSheenOpacity,
      ),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: Colors.white.withValues(alpha: borderOpacity),
        width: 1.15,
      ),
      boxShadow: liquidShadows(elevated: elevated, glowColor: glowColor),
    );
  }
}

/// Paints shifted contact + floating drop shadows strictly OUTSIDE the glass
/// silhouette using an even-odd clip path, ensuring zero dark shadow pixels
/// bleed behind `BackdropFilter`.
class LiquidGlassShadow extends StatelessWidget {
  const LiquidGlassShadow({
    super.key,
    required this.child,
    this.radius = AppRadius.value,
    this.borderRadius,
    this.elevated = true,
    this.selected = false,
    this.glowColor,
    this.intensity = 1.0,
  });

  final Widget child;
  final double radius;
  final BorderRadius? borderRadius;
  final bool elevated;
  final bool selected;
  final Color? glowColor;
  final double intensity;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _LiquidGlassOuterShadowPainter(
        borderRadius: borderRadius ?? BorderRadius.circular(radius),
        elevated: elevated,
        selected: selected,
        glowColor: glowColor,
        intensity: intensity,
      ),
      child: child,
    );
  }
}

class _LiquidGlassOuterShadowPainter extends CustomPainter {
  const _LiquidGlassOuterShadowPainter({
    required this.borderRadius,
    required this.elevated,
    required this.selected,
    required this.glowColor,
    required this.intensity,
  });

  final BorderRadius borderRadius;
  final bool elevated;
  final bool selected;
  final Color? glowColor;
  final double intensity;

  static double _sigma(double blurRadius) => blurRadius * 0.57735 + 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    if (intensity <= 0.005 || size.width <= 4 || size.height <= 4) return;
    final outerBounds = Offset.zero & size;
    final rrect = borderRadius.resolve(TextDirection.ltr).toRRect(outerBounds);

    final clipPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(outerBounds.inflate(80))
      ..addRRect(rrect);

    canvas.save();
    canvas.clipPath(clipPath, doAntiAlias: false);

    void drawShadow(Color color, double blurRadius, Offset offset) {
      final paint = Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, _sigma(blurRadius));
      canvas.drawRRect(rrect.shift(offset), paint);
    }

    if (glowColor != null) {
      drawShadow(
        glowColor!.withValues(
          alpha: (glowColor!.a * intensity).clamp(0.0, 1.0),
        ),
        28,
        Offset.zero,
      );
    } else if (selected) {
      drawShadow(
        AppColors.spotlight.withValues(
          alpha: (0.16 * intensity).clamp(0.0, 1.0),
        ),
        18,
        Offset.zero,
      );
    }

    drawShadow(
      Colors.black.withValues(
        alpha: ((elevated ? 0.44 : 0.28) * intensity).clamp(0.0, 1.0),
      ),
      elevated ? 22 : 14,
      Offset(0, elevated ? 9 : 6),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassOuterShadowPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.elevated != elevated ||
      oldDelegate.selected != selected ||
      oldDelegate.glowColor != glowColor ||
      oldDelegate.intensity != intensity;
}

/// Directional Fresnel specular rim + subtle inner liquid-bevel overlay.
class LiquidGlassRim extends StatelessWidget {
  const LiquidGlassRim({
    super.key,
    this.radius = AppRadius.value,
    this.borderRadius,
    this.intensity = 1.0,
    this.accentColor,
  });

  final double radius;
  final BorderRadius? borderRadius;
  final double intensity;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    if (intensity <= 0.005) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: CustomPaint(
        painter: _LiquidGlassRimPainter(
          borderRadius: borderRadius ?? BorderRadius.circular(radius),
          intensity: intensity,
          accentColor: accentColor,
        ),
      ),
    );
  }
}

class _LiquidGlassRimPainter extends CustomPainter {
  const _LiquidGlassRimPainter({
    required this.borderRadius,
    required this.intensity,
    required this.accentColor,
  });

  final BorderRadius borderRadius;
  final double intensity;
  final Color? accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 4 || size.height <= 4 || intensity <= 0.005) return;
    final resolved = borderRadius.resolve(TextDirection.ltr);
    final outerBounds = Offset.zero & size;
    final causticColor = accentColor == null
        ? Colors.white
        : Color.lerp(Colors.white, accentColor, 0.45)!;

    // 1. Directional Fresnel specular rim (1.25px).
    final outerRRect = resolved.toRRect(outerBounds).deflate(0.625);
    final outerRect = outerRRect.outerRect;
    final outerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..shader = LinearGradient(
        begin: const Alignment(-0.9, -1.0),
        end: const Alignment(0.9, 1.0),
        stops: const [0.0, 0.28, 0.62, 0.85, 1.0],
        colors: [
          Colors.white.withValues(alpha: (0.62 * intensity).clamp(0.0, 1.0)),
          Colors.white.withValues(alpha: (0.14 * intensity).clamp(0.0, 1.0)),
          Colors.white.withValues(alpha: (0.06 * intensity).clamp(0.0, 1.0)),
          causticColor.withValues(alpha: (0.16 * intensity).clamp(0.0, 1.0)),
          causticColor.withValues(alpha: (0.34 * intensity).clamp(0.0, 1.0)),
        ],
      ).createShader(outerRect);
    canvas.drawRRect(outerRRect, outerPaint);

    // 2. Inset upper optical bevel (0.85px).
    final innerRRect = resolved.toRRect(outerBounds).deflate(1.2);
    final innerRect = innerRRect.outerRect;
    final innerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0.0, 0.38, 1.0],
        colors: [
          Colors.white.withValues(alpha: (0.22 * intensity).clamp(0.0, 1.0)),
          Colors.transparent,
          Colors.transparent,
        ],
      ).createShader(innerRect);
    canvas.drawRRect(innerRRect, innerPaint);
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassRimPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.intensity != intensity ||
      oldDelegate.accentColor != accentColor;
}

/// VisionOS Ambient Glow Container for posters and hero cards.
///
/// Projects a diffuse, softened atmospheric aura behind the foreground card,
/// mimicking the backlight bounce of Apple TV / VisionOS spatial cards.
///
/// When [paletteUri] is provided, the glow is sourced from the artwork's
/// extracted [AmbientPalette] (shared cache with the global [AmbientBackdrop])
/// so card backlight and window ambience always agree; [glowColor] then acts
/// only as the pre-extraction fallback.
class PosterAmbientGlow extends StatefulWidget {
  const PosterAmbientGlow({
    super.key,
    required this.child,
    this.glowColor,
    this.paletteUri,
    this.paletteHeaders = const {},
    this.borderRadius = AppRadius.value,
    this.blurRadius = 38.0,
    this.spreadRadius = 2.0,
    this.offset = const Offset(0, 12),
  });

  final Widget child;
  final Color? glowColor;
  final Uri? paletteUri;
  final Map<String, String> paletteHeaders;
  final double borderRadius;
  final double blurRadius;
  final double spreadRadius;
  final Offset offset;

  @override
  State<PosterAmbientGlow> createState() => _PosterAmbientGlowState();
}

class _PosterAmbientGlowState extends State<PosterAmbientGlow> {
  @override
  void initState() {
    super.initState();
    _kickPaletteExtraction();
  }

  @override
  void didUpdateWidget(covariant PosterAmbientGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paletteUri != widget.paletteUri) {
      _kickPaletteExtraction();
    }
  }

  void _kickPaletteExtraction() {
    final uri = widget.paletteUri;
    if (uri == null || AppMotion.isTest) return;
    if (AmbientPaletteExtractor.peek(uri) != null) return;
    if (AmbientPaletteExtractor.isInFlight(uri)) return;
    unawaited(
      AmbientPaletteExtractor.extract(uri, headers: widget.paletteHeaders).then(
        (palette) {
          if (!mounted || palette == null) return;
          if (widget.paletteUri != uri) return;
          setState(() {});
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final paletteUri = widget.paletteUri;
    final palette = paletteUri != null
        ? AmbientPaletteExtractor.peek(paletteUri)
        : null;
    final glow = palette != null
        ? palette.primary.withValues(alpha: 0.30)
        : (widget.glowColor ?? Colors.white.withValues(alpha: 0.14));
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        boxShadow: [
          BoxShadow(
            color: glow,
            blurRadius: widget.blurRadius,
            spreadRadius: widget.spreadRadius,
            offset: widget.offset,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.40),
            blurRadius: 28,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: widget.child,
    );
  }
}

/// A glass panel's optical backdrop, dropped for the frames in which it cannot
/// be seen.
///
/// A page that is animating as a whole — a tab switch under an `Opacity` layer,
/// or a route flight inside the anchor-morph's clipped/scaled layer — only lets
/// its backdrop filters sample the content already painted in that layer, which
/// is the page's own transparent canvas. The gaussian and its colour matrix are
/// then paid for on every frame and never reach the screen (the refraction
/// already disappears today, which is why the fade boundary is invisible).
/// [PeekSharedFlight.glassBlurPaused] is exactly that condition, so the filter
/// is skipped while it holds and the panel keeps its tint, sheen and rim.
///
/// Chrome outside the layer (top bar, rail, window controls) is not built
/// through this gate: it must keep refracting during a tab switch.
class PeekGlassBlurGate extends StatelessWidget {
  const PeekGlassBlurGate({super.key, required this.filter, this.pause = true});

  final ImageFilter filter;

  /// When false the filter is always built, which is what an explicit
  /// `pauseBlurDuringTransition: false` asks for.
  final bool pause;

  @override
  Widget build(BuildContext context) {
    final hasGroup = BackdropGroup.of(context) != null;
    final backdrop = hasGroup
        ? BackdropFilter.grouped(filter: filter, child: const SizedBox.expand())
        : BackdropFilter(filter: filter, child: const SizedBox.expand());
    if (!pause) return backdrop;
    return AnimatedBuilder(
      animation: PeekSharedFlight.glassBlurSignals,
      builder: (context, child) =>
          PeekSharedFlight.glassBlurPaused ? const SizedBox.shrink() : child!,
      child: backdrop,
    );
  }
}

/// Pauses chrome backdrop blur during route flights, tab transitions, or explicit
/// animations (e.g. sidebar collapse) and optionally staggers restore frames so
/// multiple chrome panels do not re-compile/read back on the same settle tick.
class PeekChromeBlurGate extends StatefulWidget {
  const PeekChromeBlurGate({
    super.key,
    required this.filter,
    this.paused = false,
    this.restoreFrameDelay = 0,
    this.backdropGroupKey,
  });

  final ImageFilter filter;
  final bool paused;
  final int restoreFrameDelay;
  final BackdropKey? backdropGroupKey;

  @override
  State<PeekChromeBlurGate> createState() => _PeekChromeBlurGateState();
}

class _PeekChromeBlurGateState extends State<PeekChromeBlurGate> {
  late bool _blurVisible;
  int _restoreEpoch = 0;

  @override
  void initState() {
    super.initState();
    PeekSharedFlight.glassBlurSignals.addListener(_handleSignal);
    _blurVisible = !(widget.paused || PeekSharedFlight.glassBlurPaused);
  }

  @override
  void didUpdateWidget(covariant PeekChromeBlurGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paused != widget.paused) {
      _syncVisibility(fromBuild: true);
    }
  }

  @override
  void dispose() {
    _restoreEpoch++;
    PeekSharedFlight.glassBlurSignals.removeListener(_handleSignal);
    super.dispose();
  }

  void _handleSignal() => _syncVisibility(fromBuild: false);

  void _syncVisibility({required bool fromBuild}) {
    if (!mounted) return;
    final isPaused = widget.paused || PeekSharedFlight.glassBlurPaused;
    if (isPaused) {
      _restoreEpoch++;
      if (_blurVisible) {
        if (fromBuild) {
          _blurVisible = false;
        } else {
          setState(() => _blurVisible = false);
        }
      }
      return;
    }

    if (_blurVisible) return;
    if (AppMotion.isTest || widget.restoreFrameDelay <= 0) {
      _restoreEpoch++;
      if (fromBuild) {
        _blurVisible = true;
      } else {
        setState(() => _blurVisible = true);
      }
      return;
    }

    final epoch = ++_restoreEpoch;
    void schedule(int remaining) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            epoch != _restoreEpoch ||
            widget.paused ||
            PeekSharedFlight.glassBlurPaused) {
          return;
        }
        if (remaining <= 1) {
          setState(() => _blurVisible = true);
        } else {
          schedule(remaining - 1);
        }
      });
    }

    schedule(widget.restoreFrameDelay);
  }

  @override
  Widget build(BuildContext context) {
    if (!_blurVisible) {
      return const SizedBox.shrink();
    }
    return BackdropFilter(
      backdropGroupKey: widget.backdropGroupKey,
      filter: widget.filter,
      child: const SizedBox.expand(),
    );
  }
}

/// VisionOS Floating Liquid Glass Capsule Island bar.
class VisionGlassCapsuleIsland extends StatelessWidget {
  const VisionGlassCapsuleIsland({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.radius = AppRadius.value,
    this.blur = AppGlass.blurImmersive,
    this.enableBlur = true,
    this.pauseBlurDuringTransition = true,
    this.tint,
    this.rimIntensity = 1.0,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final double blur;
  final bool enableBlur;
  final bool pauseBlurDuringTransition;
  final Color? tint;
  final double rimIntensity;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    return Padding(
      padding:
          margin ?? const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: LiquidGlassShadow(
        radius: radius,
        elevated: true,
        child: ClipRRect(
          borderRadius: borderRadius,
          child: Stack(
            children: [
              if (enableBlur && blur > 0)
                Positioned.fill(
                  child: PeekGlassBlurGate(
                    filter: AppGlass.liquidFilter(blur),
                    pause: pauseBlurDuringTransition,
                  ),
                ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: borderRadius,
                    gradient: AppGlass.liquidMeniscusGradient(
                      tint: tint,
                      elevated: true,
                      intensity: rimIntensity,
                    ),
                  ),
                ),
              ),
              Padding(
                padding:
                    padding ??
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: child,
              ),
              Positioned.fill(
                child: LiquidGlassRim(radius: radius, intensity: rimIntensity),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// VisionOS 3D Metallic Glass Badge for quality metrics (4K, HDR, Atmos).
class VisionGlassBadge extends StatelessWidget {
  const VisionGlassBadge({
    super.key,
    required this.label,
    this.icon,
    this.accentColor,
    this.highlighted = false,
  });

  final String label;
  final IconData? icon;
  final Color? accentColor;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final tint = accentColor ?? AppColors.spotlight;
    final foreground = highlighted
        ? tint
        : (accentColor != null ? tint : Colors.white.withValues(alpha: 0.9));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted
            ? tint.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.12),
        borderRadius: AppRadius.borderBadge,
        border: Border.all(
          color: highlighted
              ? tint.withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.24),
          width: 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: foreground),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: highlighted ? FontWeight.w700 : FontWeight.w600,
              letterSpacing: 0.4,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}

class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.padding,
    this.radius = AppGlass.radiusMedium,
    this.blur = AppGlass.blurPanel,
    this.tint,
    this.elevated = false,
    this.selected = false,
    this.clipBehavior = Clip.antiAlias,
    this.pauseBlurDuringTransition = true,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final double blur;
  final Color? tint;
  final bool elevated;
  final bool selected;
  final Clip clipBehavior;
  final bool pauseBlurDuringTransition;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    final content = Padding(padding: padding ?? EdgeInsets.zero, child: child);
    return LiquidGlassShadow(
      radius: radius,
      elevated: elevated,
      selected: selected,
      child: ClipRRect(
        borderRadius: borderRadius,
        clipBehavior: clipBehavior,
        child: Stack(
          children: [
            if (blur > 0)
              Positioned.fill(
                child: PeekGlassBlurGate(
                  filter: AppGlass.liquidFilter(blur),
                  pause: pauseBlurDuringTransition,
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: borderRadius,
                  gradient: AppGlass.liquidMeniscusGradient(
                    tint: tint,
                    elevated: elevated,
                    selected: selected,
                  ),
                ),
              ),
            ),
            content,
            Positioned.fill(
              child: LiquidGlassRim(
                radius: radius,
                accentColor: selected ? AppColors.spotlight : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Turnkey frosted glass sheet/dialog container with continuous curvature and optical blur.
class GlassSheet extends StatelessWidget {
  const GlassSheet({
    super.key,
    required this.child,
    this.padding,
    this.radius = AppRadius.stage,
    this.borderRadius,
    this.blur = AppGlass.blurPanel,
    this.tint,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final BorderRadiusGeometry? borderRadius;
  final double blur;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final effectiveRadius =
        borderRadius ?? BorderRadius.vertical(top: Radius.circular(radius));
    final isTopOnly = borderRadius == null;
    return Container(
      decoration: BoxDecoration(
        borderRadius: effectiveRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 32,
            offset: isTopOnly ? const Offset(0, -8) : const Offset(0, 16),
            blurStyle: BlurStyle.outer,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: effectiveRadius,
        child: Stack(
          children: [
            if (blur > 0)
              Positioned.fill(
                child: BackdropFilter(
                  filter: AppGlass.liquidFilter(blur),
                  child: const SizedBox.expand(),
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color:
                      tint ??
                      AppColors.searchPanelSurface.withValues(
                        alpha: 0x78 / 255,
                      ),
                  borderRadius: isTopOnly ? null : effectiveRadius,
                  border: isTopOnly
                      ? null
                      : Border.all(
                          color: Colors.white.withValues(alpha: 0.32),
                          width: 1.2,
                        ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.18, 0.52, 1.0],
                      colors: [
                        Colors.white.withValues(alpha: 0.22),
                        Colors.white.withValues(alpha: 0.06),
                        Colors.white.withValues(alpha: 0.02),
                        Colors.white.withValues(alpha: 0.08),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (isTopOnly)
              Positioned.fill(
                child: CustomPaint(
                  painter: _GlassTopRimPainter(
                    radius: radius,
                    color: Colors.white.withValues(alpha: 0.52),
                    strokeWidth: 1.2,
                  ),
                ),
              ),
            Padding(padding: padding ?? EdgeInsets.zero, child: child),
          ],
        ),
      ),
    );
  }
}

class _GlassTopRimPainter extends CustomPainter {
  const _GlassTopRimPainter({
    required this.radius,
    required this.color,
    required this.strokeWidth,
  });

  final double radius;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        stops: const [0.0, 0.5, 1.0],
        colors: [
          color.withValues(alpha: 0.18),
          color,
          color.withValues(alpha: 0.18),
        ],
      ).createShader(bounds);

    final halfStroke = strokeWidth / 2;
    final r = (radius - halfStroke).clamp(0.0, size.width / 2);
    final path = Path()
      ..moveTo(halfStroke, radius)
      ..arcToPoint(Offset(radius, halfStroke), radius: Radius.circular(r))
      ..lineTo(
        (size.width - radius).clamp(halfStroke, size.width - halfStroke),
        halfStroke,
      )
      ..arcToPoint(
        Offset(size.width - halfStroke, radius),
        radius: Radius.circular(r),
      );

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _GlassTopRimPainter oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// Global Apple VisionOS Full-Window Spatial Ambient Backdrop.
///
/// Sits at the root of `HomeShell` behind the sidebar, top bar, and all pages,
/// refracting the active movie's artwork and multi-hue spatial color wash
/// (`暖金环境光` / `赛博紫环境光` / `深空蓝环境光`) across the entire window.
class AmbientBackdrop extends StatefulWidget {
  const AmbientBackdrop({super.key, required this.child});

  final Widget child;

  @override
  State<AmbientBackdrop> createState() => _AmbientBackdropState();
}

class _AmbientBackdropState extends State<AmbientBackdrop> {
  static const _ambientThemes = [
    // 0: 暖金沙漠环境光 (Warm Dune Amber / Sunset Cinema)
    [Color(0xFF6B421B), Color(0xFF33213B), Color(0xFF101729)],
    // 1: 赛博霓虹紫环境光 (Cyberpunk Violet / Indigo Nebula)
    [Color(0xFF542373), Color(0xFF1F2F63), Color(0xFF0D1324)],
    // 2: 深空星云蓝环境光 (Interstellar Deep Nebula Blue / Cyan)
    [Color(0xFF174F7A), Color(0xFF1E355E), Color(0xFF0C1222)],
  ];

  /// Kicks an artwork palette extraction (idempotent, deduped by the
  /// extractor) and rebuilds once the palette lands so the gradient can
  /// crossfade from the fallback hash theme into true artwork colors.
  void _kickPaletteExtraction(SpatialAmbientState ambient) {
    final uri = ambient.imageUri;
    if (uri == null) return;
    if (AmbientPaletteExtractor.peek(uri) != null) return;
    if (AmbientPaletteExtractor.isInFlight(uri)) return;
    unawaited(
      AmbientPaletteExtractor.extract(uri, headers: ambient.imageHeaders).then((
        palette,
      ) {
        if (!mounted || palette == null) return;
        if (SpatialAmbientController.instance.value.imageUri != uri) return;
        setState(() {});
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AmbientBackdropScope(
      child: ValueListenableBuilder<SpatialAmbientState>(
        valueListenable: SpatialAmbientController.instance,
        builder: (context, ambient, child) {
          final themeIndex =
              ((ambient.itemId?.hashCode.abs() ?? ambient.paletteSeed) +
                  ambient.paletteSeed) %
              _ambientThemes.length;

          // Dynamic artwork palette takes precedence over the fixed hash
          // themes once extraction completes; tests stay on the deterministic
          // fallback so they never wait on image decoding.
          AmbientPalette? palette;
          final ambientUri = ambient.imageUri;
          if (ambientUri != null && !AppMotion.isTest) {
            palette = AmbientPaletteExtractor.peek(ambientUri);
            if (palette == null) _kickPaletteExtraction(ambient);
          }
          final colors = palette?.gradient ?? _ambientThemes[themeIndex];

          final animDuration = AppMotion.responsive(
            context,
            const Duration(milliseconds: 420),
          );
          const animCurve = Cubic(0.16, 1.0, 0.3, 1.0);

          return Stack(
            fit: StackFit.expand,
            children: [
              // Cached static RepaintBoundary for spatial ambient backdrop & frost veil.
              // Gradient colors smoothly animate without re-triggering a second full-window
              // Gaussian blur crossfade when palette extraction completes.
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        AnimatedContainer(
                          duration: animDuration,
                          curve: animCurve,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: colors,
                              stops: const [0.0, 0.52, 1.0],
                            ),
                          ),
                        ),
                        AnimatedSwitcher(
                          duration: animDuration,
                          switchInCurve: animCurve,
                          switchOutCurve: Curves.easeInCubic,
                          child: ambient.imageUri == null
                              ? const SizedBox.shrink(
                                  key: ValueKey('global-ambient-art-none'),
                                )
                              : _BlurredAmbientArtwork(
                                  key: ValueKey(
                                    'global-ambient-art-${ambient.imageUri}',
                                  ),
                                  uri: ambient.imageUri!,
                                  headers: ambient.imageHeaders,
                                ),
                        ),
                        AnimatedContainer(
                          duration: animDuration,
                          curve: animCurve,
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: const Alignment(-0.38, -0.48),
                              radius: 1.15,
                              colors: [
                                colors.first.withValues(alpha: 0.55),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment(0.58, 0.44),
                              radius: 1.05,
                              colors: [Color(0x4438BDF8), Colors.transparent],
                            ),
                          ),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.18),
                                Colors.black.withValues(alpha: 0.38),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              child!,
            ],
          );
        },
        child: widget.child,
      ),
    );
  }
}

class _BlurredAmbientArtwork extends StatelessWidget {
  const _BlurredAmbientArtwork({
    super.key,
    required this.uri,
    required this.headers,
  });

  final Uri uri;
  final Map<String, String> headers;

  static const double _downsample = 3.0;
  static const double _overscan = 1.14;
  static const double _sigma = 14.0;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth / _downsample;
          final height = constraints.maxHeight / _downsample;
          if (width < 1 || height < 1) return const SizedBox.shrink();
          return ClipRect(
            child: OverflowBox(
              minWidth: width,
              maxWidth: width,
              minHeight: height,
              maxHeight: height,
              child: Transform.scale(
                scale: _downsample * _overscan,
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: _sigma,
                    sigmaY: _sigma,
                    tileMode: TileMode.mirror,
                  ),
                  child: Opacity(
                    opacity: 0.52,
                    child: PeekMediaImage(
                      uri: uri,
                      headers: headers,
                      kind: PeekMediaImageKind.backdrop,
                      memCacheWidth: 256,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
