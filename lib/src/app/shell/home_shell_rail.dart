import 'dart:math' as math;
import 'dart:ui';

import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:flutter/material.dart';

/// Descriptor for a primary navigation destination inside [HomeShell].
class AppShellDestination {
  const AppShellDestination(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Expandable frosted-glass navigation rail on the left side of [HomeShell].
class HomeShellRail extends StatelessWidget {
  const HomeShellRail({
    super.key,
    required this.extended,
    required this.progress,
    required this.isAnimating,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.canToggle,
    required this.onToggle,
  });

  final bool extended;
  final double progress;
  final bool isAnimating;
  final List<AppShellDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool canToggle;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final width = 80.0 + (144.0 * progress);
    return SizedBox(
      key: const ValueKey('app-sidebar'),
      width: width,
      child: Container(
        margin: EdgeInsets.zero,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.18),
              Colors.white.withValues(alpha: 0.06),
            ],
          ),
          borderRadius: AppRadius.borderRadius,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.34),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.38),
              blurRadius: 38,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: AppRadius.borderRadius,
          child: Stack(
            children: [
              if (!isAnimating)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 224,
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: AppGlass.blurImmersive,
                      sigmaY: AppGlass.blurImmersive,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: 208,
                  maxWidth: 208,
                  child: _AppRailContents(
                    extended: extended,
                    progress: progress,
                    destinations: destinations,
                    selectedIndex: selectedIndex,
                    onSelected: onSelected,
                    canToggle: canToggle,
                    onToggle: onToggle,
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

class _AppRailContents extends StatelessWidget {
  const _AppRailContents({
    required this.extended,
    required this.progress,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.canToggle,
    required this.onToggle,
  });

  final bool extended;
  final double progress;
  final List<AppShellDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool canToggle;
  final VoidCallback onToggle;

  static const List<int> _mediaGroup = [0, 1, 2, 4];
  static const List<int> _utilityGroup = [5, 6, 3];

  static double destinationYOffset(int index) {
    switch (index) {
      case 0:
        return 0.0;
      case 1:
        return 52.0;
      case 2:
        return 104.0;
      case 4:
        return 156.0;
      case 5:
        return 224.0;
      case 6:
        return 276.0;
      case 3:
        return 328.0;
      default:
        return index * 52.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pillWidth = 44.0 + (148.0 * progress);
    final listHorizontalPadding = 10.0 - (2.0 * progress);
    return Column(
      children: [
        _RailBrand(progress: _motionInterval(progress, 0.1, 0.55)),
        _RailToggle(
          extended: extended,
          revealProgress: _motionInterval(progress, 0.16, 0.62),
          enabled: canToggle,
          onPressed: onToggle,
        ),
        const SizedBox(height: 18),
        Expanded(
          child: PeekSmoothScroll(
            child: ListView(
              padding: EdgeInsets.symmetric(horizontal: listHorizontalPadding),
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _LiquidRailIndicator(
                      key: const ValueKey('liquid-rail-indicator'),
                      selectedIndex: selectedIndex,
                      pillWidth: pillWidth,
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Media exploration group
                        for (var i = 0; i < _mediaGroup.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _RailDestination(
                              destination: destinations[_mediaGroup[i]],
                              extended: extended,
                              pillWidth: pillWidth,
                              revealProgress: _motionInterval(
                                progress,
                                0.22 + (i * 0.055),
                                0.68 + (i * 0.055),
                              ),
                              selected: _mediaGroup[i] == selectedIndex,
                              onTap: () => onSelected(_mediaGroup[i]),
                            ),
                          ),
                        // Frosted architectural micro-divider
                        _RailSectionDivider(
                          extended: extended,
                          progress: progress,
                          label: '系统管理',
                        ),
                        // System utilities group
                        for (var i = 0; i < _utilityGroup.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _RailDestination(
                              destination: destinations[_utilityGroup[i]],
                              extended: extended,
                              pillWidth: pillWidth,
                              revealProgress: _motionInterval(
                                progress,
                                0.44 + (i * 0.055),
                                0.88 + (i * 0.055),
                              ),
                              selected: _utilityGroup[i] == selectedIndex,
                              onTap: () => onSelected(_utilityGroup[i]),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Apple Dynamic Island-inspired Asymmetric Liquid Stretch Indicator.
///
/// When moving between rail items, the leading edge shoots ahead while the
/// trailing edge follows with elastic tension, causing the glass capsule to
/// stretch like a liquid droplet across the gap before snapping into place.
class _LiquidRailIndicator extends StatefulWidget {
  const _LiquidRailIndicator({
    super.key,
    required this.selectedIndex,
    required this.pillWidth,
  });

  final int selectedIndex;
  final double pillWidth;

  @override
  State<_LiquidRailIndicator> createState() => _LiquidRailIndicatorState();
}

class _LiquidRailIndicatorState extends State<_LiquidRailIndicator>
    with SingleTickerProviderStateMixin {
  static const double _pillHeight = 44.0;

  late final AnimationController _controller;
  late double _fromTop;
  late double _toTop;

  @override
  void initState() {
    super.initState();
    _fromTop = _AppRailContents.destinationYOffset(widget.selectedIndex);
    _toTop = _fromTop;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(_LiquidRailIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex == oldWidget.selectedIndex) return;

    final targetTop = _AppRailContents.destinationYOffset(widget.selectedIndex);
    if (AppMotion.isTest || MediaQuery.disableAnimationsOf(context)) {
      _fromTop = targetTop;
      _toTop = targetTop;
      _controller.value = 1.0;
      return;
    }

    _fromTop = _currentTopEdge;
    _toTop = targetTop;
    _controller.forward(from: 0.0);
  }

  double get _currentTopEdge {
    final raw = _controller.value;
    final movingDown = _toTop >= _fromTop;
    final curve = movingDown
        ? const Interval(0.14, 1.0, curve: Cubic(0.28, 1.32, 0.52, 1.0))
        : const Interval(0.0, 0.48, curve: Curves.easeOutCubic);
    return _fromTop + ((_toTop - _fromTop) * curve.transform(raw));
  }

  double get _currentBottomEdge {
    final raw = _controller.value;
    final fromBottom = _fromTop + _pillHeight;
    final toBottom = _toTop + _pillHeight;
    final movingDown = _toTop >= _fromTop;
    final curve = movingDown
        ? const Interval(0.0, 0.48, curve: Curves.easeOutCubic)
        : const Interval(0.14, 1.0, curve: Cubic(0.28, 1.32, 0.52, 1.0));
    return fromBottom + ((toBottom - fromBottom) * curve.transform(raw));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final top = _currentTopEdge;
        final bottom = _currentBottomEdge;
        final height = (bottom - top).clamp(36.0, _pillHeight * 3.2);
        final stretchRatio = height / _pillHeight;
        final scaleX = (1.0 / math.sqrt(stretchRatio)).clamp(0.84, 1.07);
        return Positioned(
          top: top,
          left: 0,
          width: widget.pillWidth,
          height: height,
          child: Transform.scale(
            scaleX: scaleX,
            scaleY: 1.0,
            alignment: Alignment.center,
            child: child!,
          ),
        );
      },
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.34),
                Colors.white.withValues(alpha: 0.14),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.54),
              width: 1.2,
            ),
            borderRadius: BorderRadius.circular(22.0),
            boxShadow: [
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.18),
                blurRadius: 22,
                spreadRadius: -2,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RailDestination extends StatefulWidget {
  const _RailDestination({
    required this.destination,
    required this.extended,
    required this.pillWidth,
    required this.revealProgress,
    required this.selected,
    required this.onTap,
  });

  final AppShellDestination destination;
  final bool extended;
  final double pillWidth;
  final double revealProgress;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_RailDestination> createState() => _RailDestinationState();
}

class _RailDestinationState extends State<_RailDestination> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final destination = widget.destination;
    final selected = widget.selected;
    final extended = widget.extended;
    final onTap = widget.onTap;
    final revealProgress = widget.revealProgress;
    final pillWidth = widget.pillWidth;

    final item = Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: selected ? 1.0 : 0.0),
        duration: AppMotion.responsive(context, AppMotion.fast),
        curve: PeekCurves.spatialEnter,
        builder: (context, selection, child) {
          final hoverAlpha = _isHovered ? 0.95 : 0.68;
          final foreground = Color.lerp(
            Colors.white.withValues(alpha: hoverAlpha),
            Colors.white,
            selection,
          );
          final textHoverAlpha = _isHovered ? 0.95 : 0.72;
          final textColor = Color.lerp(
            Colors.white.withValues(alpha: textHoverAlpha),
            Colors.white,
            selection,
          );

          return Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: pillWidth,
              height: 44,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Circular glass hover indicator matching selected pill geometry (r=22)
                  Positioned.fill(
                    child: AnimatedOpacity(
                      key: ValueKey(
                        'sidebar-destination-hover-${destination.label}',
                      ),
                      opacity: (_isHovered && !selected) ? 1.0 : 0.0,
                      duration: AppMotion.responsive(context, AppMotion.fast),
                      curve: Curves.easeOutCubic,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Colors.white.withValues(alpha: 0.22),
                                Colors.white.withValues(alpha: 0.08),
                              ],
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.44),
                              width: 1.1,
                            ),
                            borderRadius: BorderRadius.circular(22.0),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.white.withValues(alpha: 0.12),
                                blurRadius: 16,
                                spreadRadius: -1,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Bounded interactive Material and InkWell
                  Positioned.fill(
                    child: Material(
                      key: ValueKey('sidebar-destination-${destination.label}'),
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(22.0),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onTap,
                        onHover: (hovered) {
                          if (_isHovered != hovered) {
                            setState(() => _isHovered = hovered);
                          }
                        },
                        borderRadius: BorderRadius.circular(22.0),
                        hoverColor: Colors.transparent,
                        splashColor: Colors.white.withValues(alpha: 0.12),
                        highlightColor: Colors.transparent,
                        child: OverflowBox(
                          alignment: Alignment.centerLeft,
                          minWidth: 192,
                          maxWidth: 192,
                          minHeight: 44,
                          maxHeight: 44,
                          child: Row(
                            children: [
                              SizedBox(
                                width: 44,
                                child: Center(
                                  child: Transform.scale(
                                    scale: 1 + (0.08 * selection),
                                    child: Icon(
                                      selected
                                          ? destination.selectedIcon
                                          : destination.icon,
                                      color: foreground,
                                      size: 22,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _RailReveal(
                                  progress: revealProgress,
                                  child: Text(
                                    destination.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.clip,
                                    style: TextStyle(
                                      color: textColor,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    return extended ? item : Tooltip(message: destination.label, child: item);
  }
}

class _RailBrand extends StatelessWidget {
  const _RailBrand({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 16, 12, 10),
      child: SizedBox(
        height: 54,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _BrandMark(),
            const SizedBox(width: 12),
            Expanded(
              child: _RailReveal(
                progress: progress,
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PEeK',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'PRIVATE CINEMA',
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(
                        color: Colors.white70,
                        fontFamily: 'Cascadia Mono',
                        fontSize: 9,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'PEeK',
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const RadialGradient(
            center: Alignment(-0.3, -0.3),
            radius: 0.9,
            colors: [Colors.white, AppColors.cyanLight, AppColors.accentBlue],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.85),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.28),
              blurRadius: 18,
            ),
          ],
        ),
        child: const Icon(
          Icons.play_arrow_rounded,
          color: AppColors.canvas,
          size: 26,
        ),
      ),
    );
  }
}

class _RailToggle extends StatelessWidget {
  const _RailToggle({
    required this.extended,
    required this.revealProgress,
    required this.enabled,
    required this.onPressed,
  });

  final bool extended;
  final double revealProgress;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tooltip = enabled
        ? extended
              ? '收起侧栏（Ctrl+B）'
              : '展开侧栏（Ctrl+B）'
        : '窗口加宽后可展开侧栏';
    final button = AnimatedRotation(
      turns: extended ? 0.5 : 0,
      duration: AppMotion.responsive(context, AppMotion.standard),
      curve: Curves.easeOutBack,
      child: IconButton(
        key: const ValueKey('sidebar-toggle'),
        onPressed: enabled ? onPressed : null,
        tooltip: tooltip,
        icon: const Icon(Icons.keyboard_double_arrow_right_rounded),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          button,
          const SizedBox(width: 8),
          Expanded(
            child: _RailReveal(
              progress: revealProgress,
              child: Text(
                '收起侧栏',
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RailReveal extends StatelessWidget {
  const _RailReveal({required this.progress, required this.child});

  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (progress <= 0) return const SizedBox.shrink();
    return Opacity(
      opacity: progress,
      child: Transform.translate(
        offset: Offset(-10 * (1 - progress), 0),
        child: Transform.scale(
          scale: 0.98 + (0.02 * progress),
          alignment: Alignment.centerLeft,
          child: child,
        ),
      ),
    );
  }
}

class _RailSectionDivider extends StatelessWidget {
  const _RailSectionDivider({
    required this.extended,
    required this.progress,
    required this.label,
  });

  final bool extended;
  final double progress;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 16,
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: (14.0 - (4.0 * progress)).clamp(8.0, 14.0),
          ),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 1,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.white.withValues(alpha: 0.25),
                        if (extended)
                          Colors.white.withValues(alpha: 0.12)
                        else
                          Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              if (progress > 0.45) ...[
                const SizedBox(width: 8),
                _RailReveal(
                  progress: _motionInterval(progress, 0.45, 0.85),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                      color: Colors.white.withValues(alpha: 0.45),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    height: 1,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.12),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

double _motionInterval(double value, double begin, double end) {
  return ((value - begin) / (end - begin)).clamp(0.0, 1.0).toDouble();
}
