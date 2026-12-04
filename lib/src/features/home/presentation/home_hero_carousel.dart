import 'dart:async';
import 'dart:ui';

import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/features/player/presentation/global_playback_coordinator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// VisionOS Full-Bleed Dynamic Ambient Light Backdrop.
///
/// Uses the active movie's artwork + multi-hue atmospheric color wash
/// (`暖金环境光` / `赛博紫环境光` / `深空蓝环境光`) so all foreground liquid glass
/// panels refract living movie colors.
class VisionSpatialAmbientBackdrop extends StatelessWidget {
  const VisionSpatialAmbientBackdrop({
    super.key,
    required this.item,
    required this.paletteSeed,
  });

  final MediaItem? item;
  final int paletteSeed;

  static const _ambientThemes = [
    // 0: 暖金沙漠环境光 (Warm Dune Amber)
    // dart-define-allow-color: hero ambient backdrop theme palette
    [Color(0xFF5C3A16), Color(0xFF2E1C10), Color(0xFF0E131F)],
    // 1: 赛博霓虹紫环境光 (Cyberpunk Violet/Magenta)
    // dart-define-allow-color: hero ambient backdrop theme palette
    [Color(0xFF4A1D66), Color(0xFF1A2552), Color(0xFF090D1A)],
    // 2: 深空星云蓝环境光 (Interstellar Deep Nebula Blue)
    // dart-define-allow-color: hero ambient backdrop theme palette
    [Color(0xFF124268), Color(0xFF1A2C4E), Color(0xFF080C16)],
  ];

  @override
  Widget build(BuildContext context) {
    final uri = item?.backdropUri ?? item?.imageUri;
    final themeIndex =
        ((item?.id.hashCode.abs() ?? paletteSeed) + paletteSeed) %
        _ambientThemes.length;
    final colors = _ambientThemes[themeIndex];

    return RepaintBoundary(
      child: AnimatedSwitcher(
        duration: AppMotion.responsive(
          context,
          const Duration(milliseconds: 420),
        ),
        switchInCurve: const Cubic(0.16, 1.0, 0.3, 1.0),
        switchOutCurve: Curves.easeInCubic,
        child: RepaintBoundary(
          key: ValueKey('ambient-${item?.id ?? 'none'}-$paletteSeed'),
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
              if (uri != null)
                Transform.scale(
                  scale: 1.14,
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(
                      // dart-define-allow-blur: full-bleed hero ambient artwork wash
                      sigmaX: 42,
                      sigmaY: 42,
                      tileMode: TileMode.mirror,
                    ),
                    child: Opacity(
                      opacity: 0.58,
                      child: PeekMediaImage(
                        uri: uri,
                        headers: item?.imageHeaders ?? const {},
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
                    center: const Alignment(-0.35, -0.45),
                    radius: 1.25,
                    colors: [
                      colors.first.withValues(alpha: 0.42),
                      Colors.black.withValues(alpha: 0.35),
                      Colors.black.withValues(alpha: 0.62),
                    ],
                    stops: const [0.0, 0.55, 1.0],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// VisionOS Liquid Glass Surface container with optical vibrancy refraction,
/// curved upper meniscus sheen, and directional Fresnel specular rim.
class VisionLiquidGlassPanel extends StatelessWidget {
  const VisionLiquidGlassPanel({
    super.key,
    required this.child,
    this.radius = AppRadius.value,
    this.padding,
    this.blur = 34.0,
    this.topAlpha = 0.17,
    this.bottomAlpha = 0.06,
    this.borderAlpha = 0.34,
    this.hasBackdropBlur = true,
    this.tint,
    this.accentColor,
    this.pauseBlurDuringTransition = true,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final double blur;
  final double topAlpha;
  final double bottomAlpha;
  final double borderAlpha;
  final bool hasBackdropBlur;
  final Color? tint;
  final Color? accentColor;
  final bool pauseBlurDuringTransition;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    return LiquidGlassShadow(
      radius: radius,
      elevated: true,
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          children: [
            if (hasBackdropBlur && blur > 0)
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
                    tint: tint ?? AppColors.canvas.withValues(alpha: 0.14),
                    elevated: true,
                    topSheenOpacity: topAlpha,
                    bottomSheenOpacity: bottomAlpha,
                  ),
                ),
              ),
            ),
            Padding(padding: padding ?? EdgeInsets.zero, child: child),
            Positioned.fill(
              child: LiquidGlassRim(
                radius: radius,
                intensity: (borderAlpha / 0.32).clamp(0.45, 1.2),
                accentColor: accentColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Top greeting and refresh control header on the authenticated home page.
class HomeHeading extends StatelessWidget {
  const HomeHeading({
    super.key,
    required this.account,
    required this.refreshing,
    required this.onRefresh,
  });

  final AuthenticatedServer account;
  final bool refreshing;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final greeting = hour < 6
        ? '夜深了'
        : hour < 12
        ? '早上好'
        : hour < 18
        ? '下午好'
        : '晚上好';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showBadge = constraints.maxWidth >= 620;
          return Row(
            children: [
              if (showBadge) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: AppRadius.borderRadius,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.34),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'VisionOS Spatial Cinema',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        '$greeting，${account.userName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        account.server.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontFamily: 'Cascadia Mono',
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: AppRadius.borderRadius,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.30),
                  ),
                ),
                child: IconButton(
                  key: const ValueKey('home-refresh'),
                  tooltip: '刷新首页',
                  visualDensity: VisualDensity.compact,
                  onPressed: refreshing ? null : onRefresh,
                  icon: refreshing
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.refresh_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Full-bleed panoramic billboard carousel with auto-advance and index dock.
class HomeHeroCarousel extends StatefulWidget {
  const HomeHeroCarousel({
    super.key,
    required this.items,
    required this.continueWatchingItems,
    required this.dailyRecommendations,
    required this.active,
    required this.planningItemId,
    required this.onActiveIndexChanged,
    required this.onPlay,
    required this.onDetails,
  });

  final List<MediaItem> items;
  final List<MediaItem> continueWatchingItems;
  final bool dailyRecommendations;
  final bool active;
  final String? planningItemId;
  final ValueChanged<int> onActiveIndexChanged;
  final ValueChanged<MediaItem> onPlay;
  final ValueChanged<MediaItem> onDetails;

  @override
  State<HomeHeroCarousel> createState() => _HomeHeroCarouselState();
}

/// True while the enclosing route is animating, i.e. while a flight is up.
bool _routeIsMoving(BuildContext context) {
  final route = ModalRoute.of(context);
  return route?.animation?.isAnimating ?? false;
}

class _HomeHeroCarouselState extends State<HomeHeroCarousel> {
  static const _autoAdvanceInterval = Duration(seconds: 6);
  static const int _virtualItemCount = 10000;

  late PageController _controller;
  Timer? _timer;
  int _currentIndex = 0;
  late final ValueNotifier<int> _currentIndexNotifier;
  late final ValueNotifier<bool> _hoveringNotifier = ValueNotifier<bool>(false);
  late int _currentVirtualPage;
  bool _hovering = false;
  bool _disableAnimations = false;
  Animation<double>? _secondaryAnimation;

  void _onSecondaryAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed) {
      _scheduleNext();
    } else if (status == AnimationStatus.forward ||
        status == AnimationStatus.completed) {
      _timer?.cancel();
      _timer = null;
    }
  }

  int _toVirtualPage(int realIndex) {
    if (widget.items.length <= 1) return 0;
    final middle = _virtualItemCount ~/ 2;
    final base = middle - (middle % widget.items.length);
    return base + (realIndex % widget.items.length);
  }

  @override
  void initState() {
    super.initState();
    _currentVirtualPage = _toVirtualPage(0);
    _controller = PageController(initialPage: _currentVirtualPage);
    _currentIndexNotifier = ValueNotifier<int>(0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final modalRoute = ModalRoute.of(context);
    final secAnim = modalRoute?.secondaryAnimation;
    if (secAnim != _secondaryAnimation) {
      _secondaryAnimation?.removeStatusListener(_onSecondaryAnimationStatus);
      _secondaryAnimation = secAnim;
      _secondaryAnimation?.addStatusListener(_onSecondaryAnimationStatus);
    }
    final disabled = MediaQuery.disableAnimationsOf(context);
    if (_disableAnimations != disabled) {
      _disableAnimations = disabled;
      _scheduleNext();
    } else if (_timer == null) {
      _scheduleNext();
    }
  }

  @override
  void didUpdateWidget(covariant HomeHeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldIds = oldWidget.items.map((item) => item.id).join('|');
    final nextIds = widget.items.map((item) => item.id).join('|');
    if (oldIds != nextIds) {
      _currentIndex = 0;
      _currentIndexNotifier.value = 0;
      _currentVirtualPage = _toVirtualPage(0);
      if (_controller.hasClients) {
        _controller.jumpToPage(_currentVirtualPage);
      }
    }
    _scheduleNext();
  }

  @override
  void dispose() {
    _secondaryAnimation?.removeStatusListener(_onSecondaryAnimationStatus);
    _timer?.cancel();
    _currentIndexNotifier.dispose();
    _hoveringNotifier.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _scheduleNext() {
    _timer?.cancel();
    _timer = null;
    final isRouteCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    if (!widget.active ||
        !isRouteCurrent ||
        _disableAnimations ||
        _hovering ||
        widget.items.length < 2) {
      return;
    }
    _timer = Timer(_autoAdvanceInterval, () => _move(1));
  }

  Future<void> _move(int direction) async {
    if (widget.items.length < 2 || !_controller.hasClients) return;
    final targetPage = _currentVirtualPage + direction;
    if (_disableAnimations) {
      _controller.jumpToPage(targetPage);
    } else {
      await _controller.animateToPage(
        targetPage,
        duration: const Duration(milliseconds: 620),
        curve: const Cubic(0.2, 0.0, 0.0, 1.0),
      );
    }
    if (!mounted) return;
    _scheduleNext();
  }

  Future<void> _jumpToIndex(int targetRealIndex) async {
    if (!_controller.hasClients || widget.items.isEmpty) return;
    final currentReal = _currentIndex;
    var delta = targetRealIndex - currentReal;
    if (delta > widget.items.length / 2) {
      delta -= widget.items.length;
    } else if (delta < -widget.items.length / 2) {
      delta += widget.items.length;
    }
    final targetVirtual = _currentVirtualPage + delta;
    if (_disableAnimations) {
      _controller.jumpToPage(targetVirtual);
    } else {
      await _controller.animateToPage(
        targetVirtual,
        duration: const Duration(milliseconds: 550),
        curve: const Cubic(0.2, 0.0, 0.0, 1.0),
      );
    }
    if (!mounted) return;
    _scheduleNext();
  }

  void _onVirtualPageChanged(int virtualIndex) {
    _currentVirtualPage = virtualIndex;
    final realIndex = widget.items.isEmpty
        ? 0
        : virtualIndex % widget.items.length;
    if (_currentIndex != realIndex) {
      _currentIndex = realIndex;
      _currentIndexNotifier.value = realIndex;
      widget.onActiveIndexChanged(realIndex);
    }
    _scheduleNext();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 720;
        final wideScreen = constraints.maxWidth >= 1200;
        final ultraWide = constraints.maxWidth >= 1600;
        final totalHeight = compact
            ? 420.0
            : ultraWide
            ? 580.0
            : wideScreen
            ? 540.0
            : 480.0;

        return MouseRegion(
          // The hover state must not change while a route is in the air. The
          // route covers the pointer on the way out (exit) and uncovers it on
          // the way back (enter), and both fire mid-flight: the carousel would
          // scale its artwork and darken its sides while the poster is still
          // travelling, which reads as the card jumping under the animation.
          // Nothing is lost: the next pointer move re-evaluates this once the
          // transition has settled.
          onEnter: (_) {
            if (_routeIsMoving(context)) return;
            if (!_hovering) {
              _hovering = true;
              _hoveringNotifier.value = true;
            }
            _timer?.cancel();
          },
          onExit: (_) {
            if (_routeIsMoving(context)) return;
            if (_hovering) {
              _hovering = false;
              _hoveringNotifier.value = false;
            }
            _scheduleNext();
          },
          child: Builder(
            builder: (carouselContext) => Listener(
              onPointerDown: (event) {
                PeekMotionOrigin.recordTap(
                  carouselContext,
                  event.position,
                  pointer: event.pointer,
                );
              },
              child: SizedBox(
                key: const ValueKey('home-hero'),
                height: totalHeight,
                child: VisionLiquidGlassPanel(
                  radius: AppRadius.value,
                  hasBackdropBlur: false,
                  blur: AppGlass.blurImmersive,
                  topAlpha: 0.16,
                  bottomAlpha: 0.05,
                  borderAlpha: 0.28,
                  padding: EdgeInsets.zero,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Full-Bleed Panoramic Billboard PageView
                      PageView.builder(
                        key: const ValueKey('daily-recommendation-carousel'),
                        controller: _controller,
                        allowImplicitScrolling: false,
                        itemCount: widget.items.length > 1
                            ? _virtualItemCount
                            : widget.items.length,
                        onPageChanged: _onVirtualPageChanged,
                        itemBuilder: (context, virtualIndex) {
                          final realIndex = widget.items.isEmpty
                              ? 0
                              : virtualIndex % widget.items.length;
                          final item = widget.items[realIndex];
                          return AnimatedBuilder(
                            animation: _controller,
                            builder: (context, child) {
                              double delta = 0.0;
                              if (_controller.hasClients &&
                                  _controller.position.haveDimensions) {
                                final page =
                                    _controller.page ??
                                    _currentVirtualPage.toDouble();
                                delta = (page - virtualIndex).clamp(-1.0, 1.0);
                              }
                              final deltaAbs = delta.abs();
                              if (deltaAbs < 0.0005) {
                                return child!;
                              }
                              final scale = 1.0 - (deltaAbs * 0.032);
                              final opacity = (1.0 - (deltaAbs * 0.40)).clamp(
                                0.0,
                                1.0,
                              );
                              return Transform.scale(
                                scale: scale,
                                child: Opacity(opacity: opacity, child: child),
                              );
                            },
                            child: RepaintBoundary(
                              child: _HomeHero(
                                key: ValueKey('hero-slide-${item.id}'),
                                item: item,
                                dailyRecommendation:
                                    widget.dailyRecommendations,
                                planning: widget.planningItemId == item.id,
                                hovering: _hovering,
                                hoveringListenable: _hoveringNotifier,
                                onPlay: () => widget.onPlay(item),
                                onDetails: () => widget.onDetails(item),
                              ),
                            ),
                          );
                        },
                      ),

                      // Edge Navigation Controls - seamlessly integrated into canvas edges (边缘隐形)
                      if (widget.items.length > 1) ...[
                        Positioned(
                          left: compact ? 10 : 18,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: ValueListenableBuilder<bool>(
                              valueListenable: _hoveringNotifier,
                              builder: (context, isHovering, _) =>
                                  _EdgeNavButton(
                                    key: const ValueKey('hero-previous'),
                                    icon: Icons.chevron_left_rounded,
                                    tooltip: '上一条',
                                    visible: isHovering,
                                    onTap: () => unawaited(_move(-1)),
                                  ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: compact ? 10 : 18,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: ValueListenableBuilder<bool>(
                              valueListenable: _hoveringNotifier,
                              builder: (context, isHovering, _) =>
                                  _EdgeNavButton(
                                    key: const ValueKey('hero-next'),
                                    icon: Icons.chevron_right_rounded,
                                    tooltip: '下一条',
                                    visible: isHovering,
                                    onTap: () => unawaited(_move(1)),
                                  ),
                            ),
                          ),
                        ),
                      ],

                      // Bottom-Right Integrated Index Dock
                      if (widget.items.length > 1)
                        Positioned(
                          bottom: compact ? 16 : 22,
                          right: compact ? 18 : 28,
                          child: ValueListenableBuilder<int>(
                            valueListenable: _currentIndexNotifier,
                            builder: (context, currentIndex, _) =>
                                _HeroIndexDock(
                                  currentIndex: currentIndex,
                                  itemCount: widget.items.length,
                                  onTapIndex: (i) => unawaited(_jumpToIndex(i)),
                                ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EdgeNavButton extends StatefulWidget {
  const _EdgeNavButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.visible = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool visible;

  @override
  State<_EdgeNavButton> createState() => _EdgeNavButtonState();
}

class _EdgeNavButtonState extends State<_EdgeNavButton> {
  bool _buttonHovered = false;

  @override
  Widget build(BuildContext context) {
    final isVisible = widget.visible || _buttonHovered;

    return Tooltip(
      message: isVisible ? widget.tooltip : '',
      waitDuration: const Duration(milliseconds: 350),
      child: MouseRegion(
        cursor: isVisible ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _buttonHovered = true),
        onExit: (_) => setState(() => _buttonHovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: RepaintBoundary(
            child: AnimatedOpacity(
              opacity: isVisible ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                width: _buttonHovered ? 44 : 38,
                height: _buttonHovered ? 44 : 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _buttonHovered
                      ? Colors.white.withValues(alpha: 0.32)
                      : AppColors.vignette.withValues(alpha: 0.40),
                  border: Border.all(
                    color: _buttonHovered
                        ? Colors.white.withValues(alpha: 0.65)
                        : Colors.white.withValues(alpha: 0.22),
                    width: _buttonHovered ? 1.2 : 0.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: _buttonHovered ? 0.45 : 0.22,
                      ),
                      blurRadius: _buttonHovered ? 14 : 8,
                      offset: const Offset(0, 2),
                    ),
                    if (_buttonHovered)
                      BoxShadow(
                        color: Colors.white.withValues(alpha: 0.16),
                        blurRadius: 10,
                        spreadRadius: 1,
                      ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(
                  widget.icon,
                  size: _buttonHovered ? 24 : 22,
                  color: Colors.white.withValues(
                    alpha: _buttonHovered ? 1.0 : 0.88,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroIndexDock extends StatelessWidget {
  const _HeroIndexDock({
    required this.currentIndex,
    required this.itemCount,
    required this.onTapIndex,
  });

  final int currentIndex;
  final int itemCount;
  final ValueChanged<int> onTapIndex;

  @override
  Widget build(BuildContext context) {
    if (itemCount <= 1) return const SizedBox.shrink();
    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.vignette.withValues(alpha: 0.46),
          borderRadius: AppRadius.borderCard,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.16),
            width: 0.8,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              liveRegion: true,
              label: '第 ${currentIndex + 1} 条，共 $itemCount 条每日推荐',
              child: Text(
                '${(currentIndex + 1).toString().padLeft(2, '0')} / '
                '${itemCount.toString().padLeft(2, '0')}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 1,
              height: 9,
              color: Colors.white.withValues(alpha: 0.22),
            ),
            const SizedBox(width: 8),
            ...List.generate(itemCount, (i) {
              final active = i == currentIndex;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2.5),
                child: InkWell(
                  onTap: () => onTapIndex(i),
                  borderRadius: BorderRadius.circular(4),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    width: active ? 16 : 5,
                    height: 4,
                    decoration: BoxDecoration(
                      color: active
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.30),
                      borderRadius: BorderRadius.circular(2),
                      boxShadow: active
                          ? [
                              BoxShadow(
                                color: Colors.white.withValues(alpha: 0.5),
                                blurRadius: 4,
                              ),
                            ]
                          : null,
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _EditorialMetadataRow extends StatelessWidget {
  const _EditorialMetadataRow({required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    final elements = <Widget>[];

    void addElement(Widget w) {
      if (elements.isNotEmpty) {
        elements.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: Text(
              '·',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.40),
                fontSize: 13,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        );
      }
      elements.add(w);
    }

    if (item.productionYear != null) {
      addElement(
        Text(
          '${item.productionYear}',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.90),
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            shadows: const [Shadow(color: Colors.black87, blurRadius: 8)],
          ),
        ),
      );
    }

    addElement(
      Text(
        item.kind.label,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.90),
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          shadows: const [Shadow(color: Colors.black87, blurRadius: 8)],
        ),
      ),
    );

    if (item.runTime != null && item.runTime!.inMinutes > 0) {
      addElement(
        Text(
          '${item.runTime!.inMinutes} 分钟',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.85),
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            shadows: const [Shadow(color: Colors.black87, blurRadius: 8)],
          ),
        ),
      );
    }

    if (item.communityRating != null && item.communityRating! > 0) {
      addElement(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.star_rounded,
              size: 15,
              color: AppColors.spotlightLight,
            ),
            const SizedBox(width: 3),
            Text(
              item.communityRating!.toStringAsFixed(1),
              style: const TextStyle(
                color: AppColors.spotlightLight,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                shadows: [Shadow(color: Colors.black87, blurRadius: 8)],
              ),
            ),
          ],
        ),
      );
    }

    if (item.officialRating != null && item.officialRating!.isNotEmpty) {
      addElement(
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.40),
              width: 0.8,
            ),
          ),
          child: Text(
            item.officialRating!,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.90),
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
        ),
      );
    }

    addElement(
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          color: Colors.white.withValues(alpha: 0.14),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.28),
            width: 0.8,
          ),
        ),
        child: const Text(
          '4K',
          style: TextStyle(
            color: Colors.white,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            fontFamily: 'Cascadia Mono',
          ),
        ),
      ),
    );

    addElement(
      Text(
        '杜比视界',
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.75),
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          shadows: const [Shadow(color: Colors.black87, blurRadius: 8)],
        ),
      ),
    );

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: elements,
    );
  }
}

class _HomeHero extends ConsumerWidget {
  const _HomeHero({
    super.key,
    required this.item,
    required this.dailyRecommendation,
    required this.planning,
    this.hovering = false,
    this.hoveringListenable,
    required this.onPlay,
    required this.onDetails,
  });

  final MediaItem item;
  final bool dailyRecommendation;
  final bool planning;
  final bool hovering;
  final ValueNotifier<bool>? hoveringListenable;
  final VoidCallback onPlay;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final livePos = ref.watch(
      globalPlaybackCoordinatorProvider.select((s) => s.positionFor(item.id)),
    );
    final effectivePos = (livePos != null && livePos > Duration.zero)
        ? livePos
        : item.resumePosition;
    final resumable = effectivePos > Duration.zero;
    final progress = item.runTime == null || item.runTime == Duration.zero
        ? 0.0
        : (effectivePos.inMilliseconds / item.runTime!.inMilliseconds).clamp(
            0.0,
            1.0,
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 680;
        final wideScreen = constraints.maxWidth >= 1100;

        return Stack(
          fit: StackFit.expand,
          children: [
            // 1. High-fidelity full-bleed backdrop artwork with hover breathing effect
            Positioned.fill(
              child: hoveringListenable != null
                  ? ValueListenableBuilder<bool>(
                      valueListenable: hoveringListenable!,
                      builder: (context, isHovering, artworkChild) =>
                          AnimatedScale(
                            scale: isHovering ? 1.038 : 1.0,
                            duration: const Duration(milliseconds: 750),
                            curve: Curves.easeOutCubic,
                            child: artworkChild,
                          ),
                      child: RepaintBoundary(child: _HeroArtwork(item: item)),
                    )
                  : AnimatedScale(
                      scale: hovering ? 1.038 : 1.0,
                      duration: const Duration(milliseconds: 750),
                      curve: Curves.easeOutCubic,
                      child: RepaintBoundary(child: _HeroArtwork(item: item)),
                    ),
            ),

            // 2. Dual-axis cinematic lighting gradient
            // Horizontal left-to-right vignette (ensuring 100% typography contrast)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      AppColors.vignette.withValues(alpha: 0.96),
                      AppColors.vignette.withValues(alpha: 0.85),
                      AppColors.vignette.withValues(alpha: 0.46),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.38, 0.65, 1.0],
                  ),
                ),
              ),
            ),
            // Bottom vignette
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.center,
                    colors: [
                      AppColors.vignette.withValues(alpha: 0.82),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            // Top subtle vignette for header badges
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 120,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.vignette.withValues(alpha: 0.46),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // 3. Left-Anchored Expansive Content Lockup
            Positioned(
              left: compact ? 44 : 60,
              bottom: compact ? 20 : 32,
              top: compact ? 20 : 30,
              right: compact
                  ? 20
                  : (constraints.maxWidth * 0.36).clamp(300.0, 500.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Integrated eyebrow row
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 13,
                        color: AppColors.spotlightLight,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        dailyRecommendation
                            ? '每日精选推荐'
                            : resumable
                            ? '空间续播'
                            : '精选放映',
                        style: const TextStyle(
                          color: AppColors.spotlightLight,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Large Cinematic Title
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: planning ? null : onDetails,
                      child: Text(
                        item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: compact ? 24 : (wideScreen ? 36 : 30),
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          height: 1.18,
                          shadows: const [
                            Shadow(
                              color: Colors.black87,
                              blurRadius: 18,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Integrated Editorial Metadata Line
                  _EditorialMetadataRow(item: item),

                  // Synopsis / Overview
                  if (item.overview != null &&
                      item.overview!.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      item.overview!,
                      maxLines: compact ? 2 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: compact ? 12.5 : 13.5,
                        height: 1.5,
                        shadows: const [
                          Shadow(
                            color: Colors.black54,
                            blurRadius: 10,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Resumable progress bar
                  if (resumable) ...[
                    const SizedBox(height: 10),
                    _ProjectionProgress(
                      value: progress,
                      position: effectivePos,
                      duration: item.runTime,
                    ),
                  ],

                  const SizedBox(height: 16),

                  // Action Buttons
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        key: const ValueKey('home-hero-play'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          // dart-define-allow-color: high-contrast dark ink on white hero CTA
                          foregroundColor: const Color(0xFF0A0C12),
                          shape: AppRadius.shape,
                          padding: EdgeInsets.symmetric(
                            horizontal: compact ? 20 : 26,
                            vertical: compact ? 12 : 14,
                          ),
                          elevation: 6,
                          shadowColor: Colors.black.withValues(alpha: 0.4),
                        ),
                        onPressed: planning ? null : onPlay,
                        icon: planning
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.play_arrow_rounded, size: 22),
                        label: Text(
                          resumable ? '继续播放' : '立即播放',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: compact ? 13 : 15,
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: Colors.white.withValues(alpha: 0.14),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.32),
                            width: 1.1,
                          ),
                          shape: AppRadius.shape,
                          padding: EdgeInsets.symmetric(
                            horizontal: compact ? 18 : 22,
                            vertical: compact ? 12 : 14,
                          ),
                        ),
                        onPressed: planning ? null : onDetails,
                        icon: const Icon(Icons.info_outline_rounded, size: 19),
                        label: Text(
                          '查看详情',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: compact ? 13 : 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _HeroArtwork extends StatelessWidget {
  const _HeroArtwork({required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    final uri = item.backdropUri ?? item.imageUri;
    return PeekMediaImage(
      uri: uri,
      headers: item.imageHeaders,
      kind: PeekMediaImageKind.backdrop,
      fit: BoxFit.cover,
      alignment: Alignment.centerRight,
      placeholderIconSize: 72,
    );
  }
}

class _ProjectionProgress extends StatelessWidget {
  const _ProjectionProgress({
    required this.value,
    required this.position,
    required this.duration,
  });

  final double value;
  final Duration position;
  final Duration? duration;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '观看进度 ${(value * 100).round()}%',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: AppRadius.borderRadius,
            child: LinearProgressIndicator(
              key: const ValueKey('home-hero-progress'),
              value: value,
              minHeight: 4,
              color: Colors.white,
              backgroundColor: Colors.white.withValues(alpha: 0.24),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '看到 ${formatHomeDuration(position)}'
            '${duration == null ? '' : ' / ${formatHomeDuration(duration!)}'}',
            style: const TextStyle(
              color: Colors.white70,
              fontFamily: 'Cascadia Mono',
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

/// Formats a media duration in hours/minutes for home progress labels.
String formatHomeDuration(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60);
  if (hours > 0) return '$hours 小时 $minutes 分';
  return '$minutes 分钟';
}
