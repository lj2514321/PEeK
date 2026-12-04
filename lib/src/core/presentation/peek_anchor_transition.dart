import 'dart:ui' as ui;

import 'package:embyplayer/src/core/diagnostics/interaction_trace_log.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_spring.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Hands the "a shared element is in the air" flag from the route transition
/// down to the page.
///
/// The destination page must keep its own copy of the artwork for layout but
/// stop painting it, otherwise the flight would reveal the finished poster
/// sitting in its slot from the first frame — which is exactly the "the page
/// just appeared" reading this transition exists to avoid. The flag is a
/// [ValueListenable] so only the poster slot rebuilds when it flips, not the
/// whole page, and it flips from the animation tick rather than from a build.
class PeekSharedFlight extends InheritedWidget {
  const PeekSharedFlight({
    super.key,
    required this.flying,
    this.routeAnimation,
    this.scrollOffset,
    required super.child,
  });

  /// Global notifier holding the token of the source card whose artwork is
  /// currently in flight, so the source grid card can hide its own copy and
  /// leave a clean slot until the reverse flight lands back on it.
  static final ValueNotifier<Object?> activeCardToken = ValueNotifier<Object?>(
    null,
  );

  /// Global notifier holding the opacity of the source card during flight (0.0 .. 1.0).
  ///
  /// Instead of abruptly popping visibility at the very end of the transition,
  /// the source card smoothly fades in while the flyer fades out DURING the morph flight,
  /// completing the handoff before the animation finishes.
  static final ValueNotifier<double> cardFlightOpacity = ValueNotifier<double>(
    1.0,
  );

  /// Whether any spatial/anchor route transition animation is actively running.
  ///
  /// Used by heavy chrome overlays (such as the top-right window controls or
  /// scrolled subpage app bar) to pause full-pass BackdropFilter readbacks
  /// during the 340–440 ms flight without changing resting appearance.
  static final ValueNotifier<bool> routeTransitionActive = ValueNotifier<bool>(
    false,
  );

  static int _activeTransitionCount = 0;
  static String _routeTransitionSource = 'route';
  static bool _routeTransitionPublishScheduled = false;

  /// [source] names who is flying (`anchor-morph`, `spatial`, `warmup`), so the
  /// trace can attribute a slow frame to the motion that caused it.
  static void beginRouteTransition({String source = 'route'}) {
    _activeTransitionCount++;
    _routeTransitionSource = source;
    _publishRouteTransitionState();
  }

  static void endRouteTransition() {
    if (_activeTransitionCount > 0) {
      _activeTransitionCount--;
    }
    _publishRouteTransitionState();
  }

  static void _publishRouteTransitionState() {
    final active = _activeTransitionCount > 0;
    InteractionTraceLog.instance.setRouteTransitionActive(
      active,
      source: _routeTransitionSource,
    );
    if (routeTransitionActive.value == active) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_routeTransitionPublishScheduled) return;
      _routeTransitionPublishScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _routeTransitionPublishScheduled = false;
        final next = _activeTransitionCount > 0;
        if (routeTransitionActive.value != next) {
          routeTransitionActive.value = next;
        }
      });
      return;
    }
    routeTransitionActive.value = active;
  }

  /// Whether a page is being animated as a whole inside the tab stack.
  ///
  /// `PeekIndexedTransitionStack` slides, scales and fades the destination
  /// under an `Opacity` layer for the length of a tab switch. A backdrop
  /// filter inside that layer can only sample what is already painted in it,
  /// which is the page's own transparent canvas — so the gaussian and its
  /// colour matrix are rasterized on every frame and never reach the screen.
  /// Panels read [glassBlurPaused] to skip that work.
  ///
  /// Kept separate from [routeTransitionActive] because the chrome (top bar,
  /// rail, window controls) lives *outside* the layer: it keeps its blur
  /// during a tab switch and only pauses for route flights.
  static final ValueNotifier<bool> contentMotionActive = ValueNotifier<bool>(
    false,
  );

  static int _contentMotionCount = 0;
  static bool _contentMotionPublishScheduled = false;

  static void beginContentMotion() {
    _contentMotionCount++;
    _publishContentMotionState();
  }

  static void endContentMotion() {
    if (_contentMotionCount > 0) _contentMotionCount--;
    _publishContentMotionState();
  }

  /// Publishes the ref-count as a boolean, deferred out of the build phase.
  ///
  /// The tab stack flips this from `didUpdateWidget`, i.e. while the frame is
  /// already building; notifying the glass panels there would call
  /// `markNeedsBuild` during build. [routeTransitionActive] solves the same
  /// problem the same way.
  static void _publishContentMotionState() {
    final active = _contentMotionCount > 0;
    InteractionTraceLog.instance.setContentMotionActive(active);
    if (contentMotionActive.value == active) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_contentMotionPublishScheduled) return;
      _contentMotionPublishScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _contentMotionPublishScheduled = false;
        final next = _contentMotionCount > 0;
        if (contentMotionActive.value != next) {
          contentMotionActive.value = next;
        }
      });
      return;
    }
    contentMotionActive.value = active;
  }

  /// Both signals that turn an in-page backdrop blur into pure cost: a route
  /// flight ([routeTransitionActive]) and a tab switch ([contentMotionActive]).
  static final Listenable glassBlurSignals = Listenable.merge([
    routeTransitionActive,
    contentMotionActive,
  ]);

  /// Whether in-page glass should skip its `BackdropFilter` right now.
  static bool get glassBlurPaused =>
      routeTransitionActive.value || contentMotionActive.value;

  @visibleForTesting
  static void resetContentMotionForTesting() {
    _contentMotionCount = 0;
    contentMotionActive.value = false;
  }

  final ValueListenable<bool> flying;
  final Animation<double>? routeAnimation;
  final ValueNotifier<double>? scrollOffset;

  static ValueListenable<bool>? flyingOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PeekSharedFlight>()?.flying;

  static Animation<double>? routeAnimationOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PeekSharedFlight>()
      ?.routeAnimation;

  static ValueNotifier<double>? scrollOffsetOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PeekSharedFlight>()
      ?.scrollOffset;

  @override
  bool updateShouldNotify(PeekSharedFlight oldWidget) =>
      oldWidget.flying != flying ||
      oldWidget.routeAnimation != routeAnimation ||
      oldWidget.scrollOffset != scrollOffset;
}

/// Coordinates the visibility and smooth cross-fade of a source card or avatar
/// while its shared element is actively flying inside a route transition.
class PeekFlightSourceHider extends StatelessWidget {
  const PeekFlightSourceHider({
    super.key,
    required this.token,
    required this.child,
  });

  final Object token;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Object?>(
      valueListenable: PeekSharedFlight.activeCardToken,
      builder: (context, activeToken, content) {
        if (activeToken != token) {
          return content!;
        }
        return ValueListenableBuilder<double>(
          valueListenable: PeekSharedFlight.cardFlightOpacity,
          builder: (context, opacity, slotChild) {
            if (opacity <= 0.001) {
              return Visibility(
                visible: false,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: slotChild!,
              );
            }
            if (opacity >= 0.999) {
              return slotChild!;
            }
            return Opacity(opacity: opacity.clamp(0.0, 1.0), child: slotChild!);
          },
          child: content,
        );
      },
      child: RepaintBoundary(child: child),
    );
  }
}

/// Container (anchor) transformation for page pushes.
///
/// The pressed card's artwork is a shared element: it starts exactly on the
/// card's rectangle, travels to the rectangle the destination page reserved for
/// its own poster, and hands off to the page's copy on the same frame while the
/// page fades in around it.
///
/// Five earlier revisions of this file were wrong, and the reasons are worth
/// keeping:
///
/// 1. Clipping a page-sized child to a growing rectangle produced a fade, not a
///    morph: nothing inside the window moved.
/// 2. Growing the artwork to fill the *screen* landed it on the page's 16:9
///    backdrop, not on its poster — different asset, different shape, so the
///    poster visibly re-cropped at hand-off. The destination has to be the
///    poster slot, which is why the layout is now a shared pure function.
/// 3. A freshly built provider at another size decoded again and flashed a
///    placeholder. The flight now paints the same `PeekMediaImage` the grid
///    painted, so the frame is a synchronous cache hit.
/// 4. Re-laying the artwork out at every size repainted the image and its glow
///    on every frame. The flight paints at the *destination* size once and
///    moves it with a transform, so the raster is reused.
/// 5. A non-uniform transform is what makes both shapes meet, but it also
///    stretches the artwork. It only runs when the card and the slot really are
///    the same aspect ratio (the route checks), where the scale is uniform.
class PeekAnchorMorphTransition extends StatefulWidget {
  const PeekAnchorMorphTransition({
    super.key,
    required this.animation,
    required this.secondaryAnimation,
    required this.originRect,
    required this.destination,
    required this.child,
    this.poster,
    this.source,
    this.originCardToken,
    this.originClipFractions = EdgeInsets.zero,
    this.transitionSource = 'anchor-morph',
  });

  /// Drives the flight, 0 = on the card, 1 = in the poster slot.
  final Animation<double> animation;

  /// Drives the recess of this page when another route is pushed on top.
  final Animation<double> secondaryAnimation;

  /// Global rectangle of the card that was pressed.
  final Rect originRect;

  /// Where the shared element lands, given the window size.
  final Rect Function(Size screen) destination;

  /// The card's artwork, normally the destination page's own poster widget.
  final Widget? poster;

  /// The artwork the pressed card was already showing. When the card drew a
  /// different asset than the page's poster (a 16:9 still), the flight blends
  /// the two: the source is whole at the start and gone at the end, so neither
  /// end has to swap the picture in one frame.
  final Widget? source;

  /// Optional identity token of the pressed card so the source grid can hide
  /// the stationary copy while the shared poster is in flight.
  final Object? originCardToken;

  /// When the origin card was partially clipped (e.g. at the edge of a horizontal rail),
  /// these fractional insets (0..1) define what was clipped out so that the flyer can
  /// smoothly retract to and expand from the exact visible ratio.
  final EdgeInsets originClipFractions;

  /// Trace label for this flight. The startup exerciser runs the same widget
  /// behind the splash with `warmup`, so its compile cost is not mistaken for a
  /// navigation the user actually made.
  final String transitionSource;

  final Widget child;

  /// Forward curve for the container & shared poster bursting out of the card.
  static const Curve morphCurve = Cubic(0.22, 0.86, 0.24, 1.0);

  /// Reverse curve (applied to `1 - raw`) so collapse starts immediately on
  /// Back and decelerates softly onto the source card.
  static const Curve reverseMorphCurve = Cubic(0.22, 0.68, 0.18, 1.0);

  /// Curve for the page container expanding out of [originRect] to full window.
  static const Curve containerCurve = Cubic(0.22, 0.86, 0.24, 1.0);

  /// Fraction of the transition by which the container clip reaches full window.
  static const double containerExpandEnd = 0.72;

  /// Starting corner radius of the expanding container clip.
  static const double containerStartRadius = AppRadius.value;

  /// The page fades in behind the flight. It starts almost immediately (the
  /// artwork leaves a hole in the grid that has to be covered) and is complete
  /// well before the flight lands, so the last third is the poster settling
  /// into a page that is already there.
  static const double pageFadeStart = 0.08;
  static const double pageFadeEnd = 0.62;

  /// Maximum scroll offset fallback (used only before first layout) before
  /// reverse pop switches from direct hero-poster flight to container-cover
  /// shrink-back.
  static const double maxReverseFlightScrollOffset = 280.0;

  /// Where the hand-off starts. From here the page's poster is painted under
  /// the flyer and the flyer fades out over the last tenth of the flight.
  /// Swapping the two in one frame makes every difference between them jump:
  /// the residual crop of a card that was not 2:3, and the halo and shadow the
  /// flyer does not carry.
  static const double handOffStart = 0.90;

  /// How far this page recedes when another route is pushed on top of it.
  static const double recessScale = 0.03;

  @override
  State<PeekAnchorMorphTransition> createState() =>
      _PeekAnchorMorphTransitionState();
}

class _PeekAnchorMorphTransitionState extends State<PeekAnchorMorphTransition> {
  final ValueNotifier<bool> _flying = ValueNotifier<bool>(false);
  final ValueNotifier<double> _scrollOffset = ValueNotifier<double>(0.0);
  final GlobalKey _pageChildKey = GlobalKey();
  late Listenable _mergedAnimation;
  Widget? _cachedPoster;
  Widget? _cachedSource;
  bool _transitionActive = false;
  Size? _lastScreenSize;

  @override
  void initState() {
    super.initState();
    _mergedAnimation = Listenable.merge([
      widget.animation,
      widget.secondaryAnimation,
    ]);
    _refreshCachedArtwork();
    widget.animation.addListener(_syncFlying);
    widget.animation.addStatusListener(_syncTransitionStatus);
    _scrollOffset.addListener(_onScrollOffsetChanged);
    _syncFlying();
    _syncTransitionStatus(widget.animation.status);
  }

  @override
  void didUpdateWidget(PeekAnchorMorphTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.poster != widget.poster ||
        oldWidget.source != widget.source) {
      _refreshCachedArtwork();
    }
    if (oldWidget.animation != widget.animation ||
        oldWidget.secondaryAnimation != widget.secondaryAnimation) {
      _mergedAnimation = Listenable.merge([
        widget.animation,
        widget.secondaryAnimation,
      ]);
    }
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeListener(_syncFlying);
      oldWidget.animation.removeStatusListener(_syncTransitionStatus);
      widget.animation.addListener(_syncFlying);
      widget.animation.addStatusListener(_syncTransitionStatus);
      _syncFlying();
      _syncTransitionStatus(widget.animation.status);
    }
  }

  @override
  void dispose() {
    widget.animation.removeListener(_syncFlying);
    widget.animation.removeStatusListener(_syncTransitionStatus);
    _setTransitionActive(false);
    _scrollOffset.removeListener(_onScrollOffsetChanged);
    final token = widget.originCardToken;
    if (token != null && PeekSharedFlight.activeCardToken.value == token) {
      PeekSharedFlight.activeCardToken.value = null;
      PeekSharedFlight.cardFlightOpacity.value = 1.0;
    }
    _flying.dispose();
    _scrollOffset.dispose();
    super.dispose();
  }

  void _refreshCachedArtwork() {
    _cachedPoster = widget.poster == null
        ? null
        : RepaintBoundary(child: widget.poster!);
    _cachedSource = widget.source == null
        ? null
        : RepaintBoundary(child: widget.source!);
  }

  void _syncTransitionStatus(AnimationStatus status) {
    _setTransitionActive(
      status == AnimationStatus.forward || status == AnimationStatus.reverse,
    );
  }

  void _setTransitionActive(bool active) {
    if (_transitionActive == active) return;
    _transitionActive = active;
    if (active) {
      PeekSharedFlight.beginRouteTransition(source: widget.transitionSource);
    } else {
      PeekSharedFlight.endRouteTransition();
    }
  }

  void _onScrollOffsetChanged() {
    if (widget.animation.status == AnimationStatus.reverse) {
      _syncFlying();
    }
  }

  Rect get _visibleOriginRect {
    if (widget.originClipFractions == EdgeInsets.zero) {
      return widget.originRect;
    }
    final insets = widget.originClipFractions;
    final w = widget.originRect.width;
    final h = widget.originRect.height;
    return Rect.fromLTRB(
      widget.originRect.left + w * insets.left,
      widget.originRect.top + h * insets.top,
      widget.originRect.right - w * insets.right,
      widget.originRect.bottom - h * insets.bottom,
    );
  }

  /// When a card was partially clipped at an edge, the artwork inside aligns
  /// to the visible edge so that the visible portion is not shifted or squashed.
  Alignment get _edgeAlignment {
    final insets = widget.originClipFractions;
    if (insets == EdgeInsets.zero) return Alignment.center;
    final x = insets.right > 0.005 ? -1.0 : (insets.left > 0.005 ? 1.0 : 0.0);
    final y = insets.bottom > 0.005 ? -1.0 : (insets.top > 0.005 ? 1.0 : 0.0);
    return Alignment(x, y);
  }

  /// Computes the shape adaptation progress (0.0 = origin edge shape, 1.0 = destination full shape).
  ///
  /// Shape deformation progresses smoothly in coordination with the flight, allowing
  /// the flyer to travel distortion-free and finish shape adaptation before landing.
  double _computeShapeProgress({required double raw, required bool isReverse}) {
    if (widget.originClipFractions == EdgeInsets.zero) {
      return 1.0;
    }

    const double earlyCutoff = 0.35;

    if (isReverse) {
      // In retract: pop progress p goes 0.0 -> 1.0.
      // Shape adapts from 1.0 (destination) to 0.0 (origin edge ratio) in early stage (p in 0.0..0.35).
      // Fulfills: "不要在动画末期再适配形变，应该在前期".
      final p = (1.0 - raw).clamp(0.0, 1.0);
      final t = (p / earlyCutoff).clamp(0.0, 1.0);
      final curvedT = Curves.easeInOutCubic.transform(t);
      return 1.0 - curvedT;
    } else {
      // In expand: forward progress raw goes 0.0 -> 1.0.
      // Shape blooms from 0.0 (origin edge ratio) to 1.0 (destination) in early stage (raw in 0.0..0.35).
      final t = (raw / earlyCutoff).clamp(0.0, 1.0);
      final curvedT = Curves.easeInOutCubic.transform(t);
      return curvedT;
    }
  }

  /// Calculates the flying poster's bounding box where spatial movement follows [spatialE]
  /// and edge shape / aspect ratio adaptation completes early via [shapeE].
  Rect _computeFlyingFrame({
    required Rect destination,
    required double spatialE,
    required double shapeE,
  }) {
    final origin = _visibleOriginRect;
    if (widget.originClipFractions == EdgeInsets.zero) {
      return Rect.lerp(origin, destination, spatialE) ?? destination;
    }

    final height = ui.lerpDouble(origin.height, destination.height, spatialE)!;
    final originAspect = origin.width / origin.height;
    final destAspect = destination.width / destination.height;
    final currentAspect = ui.lerpDouble(originAspect, destAspect, shapeE)!;
    final width = height * currentAspect;

    final insets = widget.originClipFractions;
    final double left;
    if (insets.left > 0.005) {
      final right = ui.lerpDouble(origin.right, destination.right, spatialE)!;
      left = right - width;
    } else {
      left = ui.lerpDouble(origin.left, destination.left, spatialE)!;
    }

    final double top;
    if (insets.top > 0.005) {
      final bottom = ui.lerpDouble(
        origin.bottom,
        destination.bottom,
        spatialE,
      )!;
      top = bottom - height;
    } else {
      top = ui.lerpDouble(origin.top, destination.top, spatialE)!;
    }

    return Rect.fromLTWH(left, top, width, height);
  }

  /// The corners touching a clipped viewport edge remain flat (radius 0) at origin,
  /// and smoothly interpolate to full corner radius at destination via [shapeE].
  BorderRadius _flyingBorderRadius(double shapeE) {
    final insets = widget.originClipFractions;
    final baseRadius = AppRadius.value;
    if (insets == EdgeInsets.zero) {
      return BorderRadius.circular(baseRadius);
    }
    final tl = (insets.left > 0.005 || insets.top > 0.005)
        ? Radius.circular(ui.lerpDouble(0.0, baseRadius, shapeE)!)
        : Radius.circular(baseRadius);
    final bl = (insets.left > 0.005 || insets.bottom > 0.005)
        ? Radius.circular(ui.lerpDouble(0.0, baseRadius, shapeE)!)
        : Radius.circular(baseRadius);
    final tr = (insets.right > 0.005 || insets.top > 0.005)
        ? Radius.circular(ui.lerpDouble(0.0, baseRadius, shapeE)!)
        : Radius.circular(baseRadius);
    final br = (insets.right > 0.005 || insets.bottom > 0.005)
        ? Radius.circular(ui.lerpDouble(0.0, baseRadius, shapeE)!)
        : Radius.circular(baseRadius);

    return BorderRadius.only(
      topLeft: tl,
      bottomLeft: bl,
      topRight: tr,
      bottomRight: br,
    );
  }

  /// Computes the flying poster's opacity throughout the flight.
  ///
  /// In retract (isReverse):
  /// - Hand-off from page poster slot: raw in [0.90, 0.999]
  /// - Mid-flight morphing travel: fully opaque (raw in [0.20, 0.90])
  /// - Final smooth landing onto the origin card: fades out (raw in [0.02, 0.20]),
  ///   completing hand-off smoothly by raw=0.02 without any late jarring pop.
  double _computeFlyerOpacity({required double raw, required bool isReverse}) {
    if (isReverse) {
      if (raw <= 0.02) {
        return 0.0;
      }
      if (raw > 0.90) {
        final t = ((0.999 - raw) / (0.999 - 0.90)).clamp(0.0, 1.0);
        return t * t * (3 - 2 * t);
      }
      if (raw >= 0.20) {
        return 1.0;
      }
      final t = ((raw - 0.02) / (0.20 - 0.02)).clamp(0.0, 1.0);
      return t * t * (3 - 2 * t);
    } else {
      if (raw < 0.90) {
        return 1.0;
      }
      final t = ((0.999 - raw) / (0.999 - 0.90)).clamp(0.0, 1.0);
      return t * t * (3 - 2 * t);
    }
  }

  /// Computes the source card's opacity while in flight.
  ///
  /// In retract (isReverse):
  /// - The source card smoothly fades in during morph (raw in [0.02, 0.20]),
  ///   reaching 100% full opacity by raw=0.02 well before the animation terminates.
  double _computeCardFlightOpacity({
    required double raw,
    required bool isReverse,
  }) {
    if (isReverse) {
      if (raw <= 0.02) return 1.0;
      if (raw >= 0.20) return 0.0;
      final t = ((0.20 - raw) / (0.20 - 0.02)).clamp(0.0, 1.0);
      return t * t * (3 - 2 * t);
    } else {
      if (raw >= 0.24) return 0.0;
      final t = ((0.24 - raw) / 0.24).clamp(0.0, 1.0);
      return t * t * (3 - 2 * t);
    }
  }

  bool _computeReverseScrolledOut([Size? screen]) {
    if (widget.animation.status != AnimationStatus.reverse) return false;
    final effectiveScreen = screen ?? _lastScreenSize;
    if (effectiveScreen == null) {
      return _scrollOffset.value >
          PeekAnchorMorphTransition.maxReverseFlightScrollOffset;
    }
    final shifted = widget
        .destination(effectiveScreen)
        .shift(Offset(0, -_scrollOffset.value));
    return shifted.bottom <= 24.0;
  }

  /// The page hides its poster while the flyer owns the slot (`raw < handOffStart`).
  ///
  /// During `[handOffStart, 0.999]`, the page poster stays visible underneath
  /// the cross-fading flyer so neither push arrival nor pop departure ever
  /// drops a frame into an empty hole.
  void _syncFlying() {
    final raw = widget.animation.value;
    final isReverse = widget.animation.status == AnimationStatus.reverse;
    final scrolledOut = _computeReverseScrolledOut();
    final flying = raw < PeekAnchorMorphTransition.handOffStart && !scrolledOut;
    if (_flying.value != flying) _flying.value = flying;

    // The pressed card stays hidden while the route transition is in progress,
    // cross-fading smoothly in [0.02, 0.20] so handoff finishes before settle.
    final token = widget.originCardToken;
    if (token != null) {
      final activeInAir =
          raw < 0.999 &&
          widget.poster != null &&
          (raw > 0.001 || widget.animation.status == AnimationStatus.forward);
      if (activeInAir) {
        if (PeekSharedFlight.activeCardToken.value != token) {
          PeekSharedFlight.activeCardToken.value = token;
        }
        final cardOpacity = _computeCardFlightOpacity(
          raw: raw,
          isReverse: isReverse,
        );
        if ((PeekSharedFlight.cardFlightOpacity.value - cardOpacity).abs() >
            0.005) {
          PeekSharedFlight.cardFlightOpacity.value = cardOpacity;
        }
      } else {
        if (PeekSharedFlight.activeCardToken.value == token) {
          PeekSharedFlight.activeCardToken.value = null;
        }
        if (PeekSharedFlight.cardFlightOpacity.value != 1.0) {
          PeekSharedFlight.cardFlightOpacity.value = 1.0;
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final screen = constraints.biggest;
        _lastScreenSize = screen;
        final baseDestination = widget.destination(screen);

        return AnimatedBuilder(
          animation: _mergedAnimation,
          builder: (context, child) {
            final raw = widget.animation.value.clamp(0.0, 1.0);
            final recess = PeekCurves.depthRecess.transform(
              widget.secondaryAnimation.value.clamp(0.0, 1.0),
            );

            // Settled and nothing on top: every layer below is already a no-op
            // by value (opacity 1 skips its save layer, `Clip.none` skips the
            // clip, a transparent scrim paints nothing), so the shape is kept.
            // It used to return the bare child here, and that changed the
            // widget type at this position — which re-inflates the whole detail
            // page at hand-off, measured as a 19 ms build frame on every open.
            final isReverse =
                widget.animation.status == AnimationStatus.reverse;
            final e = isReverse
                ? 1.0 -
                      PeekAnchorMorphTransition.reverseMorphCurve.transform(
                        1.0 - raw,
                      )
                : PeekAnchorMorphTransition.morphCurve.transform(raw);
            final startRadius = _visibleOriginRect.width < 100
                ? 12.0
                : AppRadius.value;
            final radius =
                ui.lerpDouble(startRadius, AppRadius.value, e) ??
                AppRadius.value;
            final fullRect = Offset.zero & screen;
            final currentRect =
                Rect.lerp(_visibleOriginRect, fullRect, e) ?? fullRect;

            final scrolledOut = _computeReverseScrolledOut(screen);
            final renderFlyer = raw < 0.999 && !scrolledOut;
            final destination = _scrollOffset.value > 0.5
                ? baseDestination.shift(Offset(0, -_scrollOffset.value))
                : baseDestination;
            final chromeFade = isReverse
                ? (((1.0 - e) * 3.5).clamp(0.0, 1.0) *
                      ((raw - 0.02) / 0.16).clamp(0.0, 1.0))
                : (1.0 - e).clamp(0.0, 1.0);
            final showContainerChrome =
                e < 0.999 && (isReverse ? raw > 0.02 : e < 0.85);

            final page = _pageLayer(
              child!,
              screen: screen,
              raw: raw,
              e: e,
              radius: radius,
              isReverse: isReverse,
              scrolledOut: scrolledOut,
            );
            final content = Transform.scale(
              scale: 1 - PeekAnchorMorphTransition.recessScale * recess,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (e < 0.999)
                    IgnorePointer(
                      key: const ValueKey('anchor-scrim'),
                      child: ColoredBox(
                        color: Colors.black.withValues(alpha: 0.44 * e),
                      ),
                    ),
                  if (showContainerChrome) ...[
                    Builder(
                      builder: (context) {
                        final shadowAlpha = 0.55 * chromeFade * chromeFade;
                        final shadowBlur = ui.lerpDouble(18.0, 10.0, e) ?? 14.0;
                        return Positioned.fromRect(
                          key: const ValueKey('anchor-shadow'),
                          rect: currentRect,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(radius),
                                boxShadow: shadowAlpha >= 0.01
                                    ? [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: shadowAlpha,
                                          ),
                                          blurRadius: shadowBlur,
                                          spreadRadius: 1,
                                          offset: const Offset(0, 10),
                                        ),
                                      ]
                                    : const [],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                  KeyedSubtree(key: const ValueKey('anchor-page'), child: page),
                  if (showContainerChrome)
                    Positioned.fromRect(
                      key: const ValueKey('anchor-border'),
                      rect: currentRect,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(radius),
                            border: Border.all(
                              color: Colors.white.withValues(
                                alpha: 0.35 * chromeFade,
                              ),
                              width: 1.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (renderFlyer &&
                      widget.poster != null &&
                      (!isReverse || raw > 0.02))
                    _buildFlyingPoster(
                      destination: destination,
                      spatialE: e,
                      shapeE: _computeShapeProgress(
                        raw: raw,
                        isReverse: isReverse,
                      ),
                      flyerOpacity: _computeFlyerOpacity(
                        raw: raw,
                        isReverse: isReverse,
                      ),
                      isReverse: isReverse,
                    ),
                ],
              ),
            );

            // Always the same shape. A transparent scrim and a `Transform` at
            // scale 1 cost nothing; a missing child costs the page its element.
            return Stack(
              fit: StackFit.expand,
              children: [
                content,
                IgnorePointer(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.30 * recess),
                  ),
                ),
              ],
            );
          },
          child: PeekSharedFlight(
            flying: _flying,
            routeAnimation: widget.animation,
            scrollOffset: _scrollOffset,
            child: widget.child,
          ),
        );
      },
    );
  }

  Widget _pageLayer(
    Widget child, {
    required Size screen,
    required double raw,
    required double e,
    required double radius,
    required bool isReverse,
    required bool scrolledOut,
  }) {
    final clipper = _AnchorContainerClipper(
      origin: _visibleOriginRect,
      progress: e,
      radius: radius,
    );

    final double bgOpacity;
    final double pageOpacity;
    final double pullScale;
    final Alignment pullAlignment;
    final bool showScrolledCover;
    final Widget? coverWidget = widget.source ?? widget.poster;
    double coverAlpha = 0.0;

    if (!isReverse) {
      final t =
          ((raw - PeekAnchorMorphTransition.pageFadeStart) /
                  (PeekAnchorMorphTransition.pageFadeEnd -
                      PeekAnchorMorphTransition.pageFadeStart))
              .clamp(0.0, 1.0);
      bgOpacity = 1.0;
      pageOpacity = t * t * (3 - 2 * t);
      pullScale = 1.0;
      pullAlignment = Alignment.center;
      showScrolledCover = false;
    } else {
      // Reverse collapse: shrink the container shell all the way back to the
      // pressed card (`_visibleOriginRect`) while gently pulling and dissolving
      // inner UI ahead of the tight final crop so text is never clipped sharply.
      final contentT = ((raw - 0.36) / (0.95 - 0.36)).clamp(0.0, 1.0);
      pageOpacity = contentT * contentT * (3 - 2 * contentT);
      final shellT = ((raw - 0.02) / (0.20 - 0.02)).clamp(0.0, 1.0);
      bgOpacity = shellT * shellT * (3 - 2 * shellT);

      final originCenter = _visibleOriginRect.center;
      pullAlignment = screen.width > 0 && screen.height > 0
          ? Alignment(
              ((originCenter.dx / screen.width) * 2.0 - 1.0).clamp(-1.0, 1.0),
              ((originCenter.dy / screen.height) * 2.0 - 1.0).clamp(-1.0, 1.0),
            )
          : Alignment.center;
      pullScale = ui.lerpDouble(0.86, 1.0, e)!;
      coverAlpha = ((1.0 - pageOpacity) * bgOpacity).clamp(0.0, 1.0);
      showScrolledCover =
          scrolledOut && coverWidget != null && coverAlpha > 0.001;
    }

    final settled = e >= 0.999;

    // The page fade is composited against the opaque canvas painted below it,
    // never against the grid behind the container: `bgOpacity` is 1.0 for the
    // whole forward flight, and on the reverse it only ramps up over raw
    // 0.02–0.20 while `pageOpacity` stays 0 until raw 0.36. Those ranges do not
    // overlap, so whenever the page is visible its backdrop is this flat canvas.
    //
    // That makes a veil equivalent to an `Opacity` layer, exactly:
    //   opacity: α·c·page + (1-α·c)·canvas
    //   veil:    same term for term, because the page is first composited over
    //            the canvas at full coverage and then dimmed by the veil.
    // Both equal α·c·page + (1-α·c)·canvas for a pixel with page coverage c,
    // so the veil is pixel-identical — and it costs one solid rect instead of a
    // full-window `saveLayer` re-composited on every frame of the flight.
    //
    // The `Opacity` wrapper stays in the tree with a constant value so the
    // anchored subtree is never re-parented mid-flight; it is 0.0 while the page
    // is invisible (painted by neither, exactly as before) and 1.0 otherwise
    // (`RenderOpacity` drops the layer at full alpha).
    final pageVisible = pageOpacity > 0.001;
    final veilAlpha = pageVisible ? (1.0 - pageOpacity).clamp(0.0, 1.0) : 0.0;

    return ClipRRect(
      clipper: settled ? null : clipper,
      clipBehavior: settled ? Clip.none : Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (bgOpacity > 0.001)
            ColoredBox(color: AppColors.canvas.withValues(alpha: bgOpacity)),
          if (showScrolledCover)
            Positioned.fill(
              key: const Key('scrolled-cover-box'),
              child: Opacity(
                opacity: coverAlpha,
                child: FittedBox(
                  fit: BoxFit.cover,
                  alignment: _edgeAlignment,
                  child: SizedBox(
                    width: _visibleOriginRect.width > 0
                        ? _visibleOriginRect.width
                        : 200,
                    height: _visibleOriginRect.height > 0
                        ? _visibleOriginRect.height
                        : 300,
                    child: coverWidget,
                  ),
                ),
              ),
            ),
          Opacity(
            opacity: pageVisible ? 1.0 : 0.0,
            child: Transform.scale(
              scale: pullScale,
              alignment: pullAlignment,
              child: KeyedSubtree(
                key: _pageChildKey,
                child: RepaintBoundary(child: child),
              ),
            ),
          ),
          if (veilAlpha > 0.001)
            Positioned.fill(
              child: ColoredBox(
                key: const Key('page-veil'),
                color: AppColors.canvas.withValues(alpha: veilAlpha),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFlyingPoster({
    required Rect destination,
    required double spatialE,
    required double shapeE,
    required double flyerOpacity,
    required bool isReverse,
  }) {
    if (flyerOpacity <= 0.001) {
      return const SizedBox.shrink();
    }

    // Spatial position follows spatialE; aspect ratio and edge flattening adapt
    // in the early stage via shapeE so that landing and travel are distortion-free.
    final frame = _computeFlyingFrame(
      destination: destination,
      spatialE: spatialE,
      shapeE: shapeE,
    );

    final double rawBlend;
    if (isReverse) {
      // In retract: spatialE goes from 1.0 down to 0.0.
      // The cross-fade ("渐变") completes DURING the morphing flight:
      // Starting from spatialE = 0.85 and completing at spatialE = 0.25 (blend = 0.0).
      // Fulfills: "渐变在形变过程中应该就完成了，而不是形变动画结束或即将结束再突然渐变".
      rawBlend = ((spatialE - 0.25) / (0.85 - 0.25)).clamp(0.0, 1.0);
    } else {
      rawBlend = ((spatialE - 0.15) / 0.52).clamp(0.0, 1.0);
    }
    final blend = rawBlend * rawBlend * (3 - 2 * rawBlend);

    Widget posterContent = ClipRRect(
      borderRadius: _flyingBorderRadius(shapeE),
      child: _artwork(
        blend: blend,
        destination: destination,
        frame: frame,
        alignment: _edgeAlignment,
        wide: widget.originRect.width > widget.originRect.height,
        shapeE: shapeE,
      ),
    );

    if (flyerOpacity < 0.999) {
      posterContent = Opacity(
        opacity: flyerOpacity.clamp(0.0, 1.0),
        child: posterContent,
      );
    }

    return Positioned.fromRect(
      key: const Key('flying-poster-box'),
      rect: frame,
      child: IgnorePointer(child: posterContent),
    );
  }

  /// The flying artwork.
  ///
  /// The two pieces are laid out differently on purpose. The page's poster is
  /// laid out at the poster slot's size and scaled to fill the frame, so it is
  /// exact on the frame the flight ends. The card's own still has to be exact on
  /// the frame the flight *starts*. When the origin card was clipped at an edge,
  /// the source still is laid out with its full unclipped width and offset so the
  /// visible portion matches the edge card exactly without centering distortion.
  Widget _artwork({
    required double blend,
    required Rect destination,
    required Rect frame,
    required Alignment alignment,
    required bool wide,
    required double shapeE,
  }) {
    final poster = _cachedPoster;
    final source = _cachedSource;
    if (source == null || poster == null || !wide) {
      return FittedBox(
        fit: BoxFit.cover,
        alignment: alignment,
        child: SizedBox(
          width: destination.width,
          height: destination.height,
          child: poster ?? source!,
        ),
      );
    }

    final insets = widget.originClipFractions;
    final hasClip = insets != EdgeInsets.zero;

    Widget renderedSource;
    if (hasClip && shapeE < 0.999) {
      // The edge card on the rail has unclipped dimensions larger than the visible frame.
      // Position the source artwork with the exact offset so inside the clipped flyer
      // it reveals the exact same slice of the still that was visible on the rail!
      final fullW = (1.0 - insets.left - insets.right) > 0.001
          ? frame.width / (1.0 - insets.left - insets.right)
          : frame.width;
      final fullH = (1.0 - insets.top - insets.bottom) > 0.001
          ? frame.height / (1.0 - insets.top - insets.bottom)
          : frame.height;
      final currentW = ui.lerpDouble(fullW, frame.width, shapeE)!;
      final currentH = ui.lerpDouble(fullH, frame.height, shapeE)!;
      final currentLeft = ui.lerpDouble(-fullW * insets.left, 0.0, shapeE)!;
      final currentTop = ui.lerpDouble(-fullH * insets.top, 0.0, shapeE)!;

      renderedSource = Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: currentLeft,
            top: currentTop,
            width: currentW,
            height: currentH,
            child: source,
          ),
        ],
      );
    } else {
      renderedSource = source;
    }

    final fittedPoster = FittedBox(
      fit: BoxFit.cover,
      alignment: alignment,
      child: SizedBox(
        width: destination.width,
        height: destination.height,
        child: poster,
      ),
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        // Fills the frame: matches the pressed card exactly at the start.
        Opacity(opacity: (1 - blend).clamp(0.0, 1.0), child: renderedSource),
        Opacity(opacity: blend.clamp(0.0, 1.0), child: fittedPoster),
      ],
    );
  }
}

class _AnchorContainerClipper extends CustomClipper<RRect> {
  const _AnchorContainerClipper({
    required this.origin,
    required this.progress,
    required this.radius,
  });

  final Rect origin;
  final double progress;
  final double radius;

  @override
  RRect getClip(Size size) {
    final full = Offset.zero & size;
    if (progress >= 0.999) {
      return RRect.fromRectAndRadius(full, Radius.circular(radius));
    }
    final rect = Rect.lerp(origin, full, progress) ?? full;
    return RRect.fromRectAndRadius(rect, Radius.circular(radius));
  }

  @override
  bool shouldReclip(_AnchorContainerClipper oldClipper) =>
      oldClipper.progress != progress ||
      oldClipper.origin != origin ||
      oldClipper.radius != radius;
}
