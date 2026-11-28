import 'dart:async';
import 'dart:ui';

import 'package:embyplayer/src/core/presentation/ambient_palette.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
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
    final topAlpha = selected ? 0.28 : (elevated ? 0.18 : 0.14);
    final bottomAlpha = selected ? 0.14 : (elevated ? 0.07 : 0.05);
    final borderAlpha = selected ? 0.52 : (elevated ? 0.34 : 0.26);

    return BoxDecoration(
      color: tint ?? Colors.white.withValues(alpha: bottomAlpha),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: topAlpha),
          Colors.white.withValues(alpha: bottomAlpha),
        ],
      ),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: Colors.white.withValues(alpha: borderAlpha),
        width: 1.2,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: elevated ? 0.36 : 0.22),
          blurRadius: elevated ? 40 : 24,
          offset: Offset(0, elevated ? 16 : 10),
        ),
        if (selected)
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.14),
            blurRadius: 24,
          ),
      ],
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
    final glow = glowColor ?? Colors.white.withValues(alpha: 0.08);
    return BoxDecoration(
      color: tint ?? Colors.white.withValues(alpha: 0.08),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: topSheenOpacity),
          Colors.white.withValues(alpha: bottomSheenOpacity),
        ],
      ),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: Colors.white.withValues(alpha: borderOpacity),
        width: 1.2,
      ),
      boxShadow: [
        BoxShadow(color: glow, blurRadius: 32, spreadRadius: 0),
        BoxShadow(
          color: Colors.black.withValues(alpha: elevated ? 0.42 : 0.26),
          blurRadius: elevated ? 42 : 24,
          offset: Offset(0, elevated ? 18 : 10),
        ),
      ],
    );
  }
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

/// VisionOS Floating Glass Capsule Island bar.
class VisionGlassCapsuleIsland extends StatelessWidget {
  const VisionGlassCapsuleIsland({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.radius = AppRadius.value,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    return Container(
      margin:
          margin ?? const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: AppGlass.visionOSDecoration(radius: radius, elevated: true),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          children: [
            Positioned.fill(
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: AppGlass.blurImmersive,
                  sigmaY: AppGlass.blurImmersive,
                ),
                child: const SizedBox.expand(),
              ),
            ),
            Padding(
              padding:
                  padding ??
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: child,
            ),
          ],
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
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final double blur;
  final Color? tint;
  final bool elevated;
  final bool selected;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    final content = Padding(padding: padding ?? EdgeInsets.zero, child: child);
    return DecoratedBox(
      decoration: AppGlass.decoration(
        radius: radius,
        tint: tint,
        elevated: elevated,
        selected: selected,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        clipBehavior: clipBehavior,
        child: blur <= 0
            ? content
            : Stack(
                children: [
                  Positioned.fill(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                      child: const SizedBox.expand(),
                    ),
                  ),
                  content,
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
                  filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                  child: const SizedBox.expand(),
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color:
                      tint ??
                      AppColors.searchPanelSurface.withValues(
                        alpha: 0xC7 / 255,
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
            if (isTopOnly)
              Positioned.fill(
                child: CustomPaint(
                  painter: _GlassTopRimPainter(
                    radius: radius,
                    color: Colors.white.withValues(alpha: 0.32),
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
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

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

          return Stack(
            fit: StackFit.expand,
            children: [
              // Cached static RepaintBoundary for spatial ambient backdrop & frost veil
              // Only re-rasterizes when SpatialAmbientState transitions, eliminating idle GPU blur thrashing
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        AnimatedSwitcher(
                          duration: AppMotion.responsive(
                            context,
                            const Duration(milliseconds: 420),
                          ),
                          switchInCurve: const Cubic(0.16, 1.0, 0.3, 1.0),
                          switchOutCurve: Curves.easeInCubic,
                          child: RepaintBoundary(
                            key: ValueKey(
                              'global-ambient-${ambient.itemId ?? 'default'}-${ambient.paletteSeed}-${palette != null}',
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: colors,
                                      stops: const [0.0, 0.52, 1.0],
                                    ),
                                  ),
                                ),
                                if (ambient.imageUri != null)
                                  Transform.scale(
                                    scale: 1.14,
                                    child: ImageFiltered(
                                      imageFilter: ImageFilter.blur(
                                        sigmaX: 42,
                                        sigmaY: 42,
                                        tileMode: TileMode.mirror,
                                      ),
                                      child: Opacity(
                                        opacity: 0.52,
                                        child: PeekMediaImage(
                                          uri: ambient.imageUri,
                                          headers: ambient.imageHeaders,
                                          kind: PeekMediaImageKind.backdrop,
                                          memCacheWidth: 256,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    ),
                                  ),
                                DecoratedBox(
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
                                      colors: [
                                        Color(0x4438BDF8),
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                              ],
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
