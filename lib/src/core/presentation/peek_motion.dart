import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:embyplayer/src/core/diagnostics/interaction_trace_log.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_anchor_transition.dart';
import 'package:embyplayer/src/core/presentation/peek_cascading_sheet.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:embyplayer/src/core/presentation/peek_spring.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

export 'package:embyplayer/src/core/presentation/peek_anchor_transition.dart';
export 'package:embyplayer/src/core/presentation/peek_cascading_sheet.dart';
export 'package:embyplayer/src/core/presentation/peek_magnetic_button.dart';
export 'package:embyplayer/src/core/presentation/peek_spring.dart';

/// Tracks the last pointer-down screen alignment so that [PeekSpatialPageRoute]
/// and modal transitions can morph directly out of (and shrink back into) the
/// exact card or button coordinate the user clicked.
abstract final class PeekMotionOrigin {
  static Alignment _lastTapAlignment = Alignment.center;

  /// Global rect of the widget that recorded the tap, when it was known.
  ///
  /// The anchor-morph transition starts as this rectangle, so it must come from
  /// the actual card that was pressed rather than a ratio of the screen.
  static Rect? _lastTapRect;
  static EdgeInsets _lastTapClipFractions = EdgeInsets.zero;

  /// Identity token of the card that recorded the tap, so the source card can
  /// hide its stationary copy while the shared poster is in flight.
  static Object? _lastTapCardToken;
  static double _lastTapCornerRadius = AppRadius.value;
  static bool _lastTapAllowReverseFlight = true;

  /// Pointer event id that claimed the last card tap.
  static int? _activeCardPointer;

  /// Optional interaction hook invoked before recording a new tap origin.
  /// Registered by the app layer to pause background prewarm work cleanly.
  static VoidCallback? onInteractionStart;

  /// How long a recorded rect stays usable. Kept long enough so opening a
  /// right-click context menu on a card and choosing "查看详情" still morphs
  /// out of that card.
  static const Duration _rectLifetime = Duration(seconds: 4);
  static final Stopwatch _sinceTap = Stopwatch();

  static Alignment get lastTapAlignment => _lastTapAlignment;

  /// Fractional insets clipped off by ancestor viewports at tap time.
  static EdgeInsets get lastTapClipFractions {
    if (!_sinceTap.isRunning ||
        _sinceTap.elapsed > _rectLifetime ||
        _lastTapRect == null) {
      return EdgeInsets.zero;
    }
    return _lastTapClipFractions;
  }

  /// The pressed widget's rect, or null when the last tap is not recent enough.
  static Rect? get lastTapRect {
    if (!_sinceTap.isRunning ||
        _sinceTap.elapsed > _rectLifetime ||
        _lastTapRect == null) {
      return null;
    }
    return _lastTapRect;
  }

  /// Corner radius of the tapped source element (defaults to [AppRadius.value]).
  static double get lastTapCornerRadius {
    if (!_sinceTap.isRunning ||
        _sinceTap.elapsed > _rectLifetime ||
        _lastTapRect == null) {
      return AppRadius.value;
    }
    return _lastTapCornerRadius;
  }

  /// Whether the tapped source remains mounted for a reverse avatar/card flight.
  static bool get lastTapAllowReverseFlight {
    if (!_sinceTap.isRunning ||
        _sinceTap.elapsed > _rectLifetime ||
        _lastTapRect == null) {
      return false;
    }
    return _lastTapAllowReverseFlight;
  }

  /// The pressed card's token, or null when the last tap is not recent enough.
  static Object? get lastTapCardToken {
    if (!_sinceTap.isRunning ||
        _sinceTap.elapsed > _rectLifetime ||
        _lastTapRect == null) {
      return null;
    }
    return _lastTapCardToken;
  }

  static void recordTapAlignment(
    BuildContext context,
    Offset globalPosition, {
    int? pointer,
  }) {
    final size = MediaQuery.maybeSizeOf(context);
    if (size == null || size.width <= 0 || size.height <= 0) return;
    final ax = ((globalPosition.dx / size.width) * 2.0 - 1.0).clamp(
      -0.84,
      0.84,
    );
    final ay = ((globalPosition.dy / size.height) * 2.0 - 1.0).clamp(
      -0.84,
      0.84,
    );
    _lastTapAlignment = Alignment(ax, ay);

    // If a card was tapped during this gesture bubble, keep the card's rect.
    // Otherwise, this tap is on a non-card surface (e.g. hero carousel, button, background),
    // so any previously recorded card rect is now stale and must be cleared.
    final recentCardTap =
        _sinceTap.isRunning && _sinceTap.elapsedMilliseconds < 32;
    final isSamePointer = pointer != null && pointer == _activeCardPointer;
    if (!recentCardTap && !isSamePointer) {
      _lastTapRect = null;
      _lastTapClipFractions = EdgeInsets.zero;
      _lastTapCardToken = null;
      _lastTapCornerRadius = AppRadius.value;
      _lastTapAllowReverseFlight = true;
      _sinceTap.stop();
      _sinceTap.reset();
    }
  }

  static void recordTap(
    BuildContext context,
    Offset globalPosition, {
    Object? cardToken,
    int? pointer,
    double cornerRadius = AppRadius.value,
    bool allowReverseFlight = true,
  }) {
    // The first recorder of a pointer owns that gesture. A shallow Listener
    // (hero panel, rail) runs after the card it contains and would replace the
    // card's rect with its own, so the flight would start from a wide container
    // and crop the artwork the whole way in.
    if (pointer != null &&
        pointer == _activeCardPointer &&
        _lastTapRect != null) {
      return;
    }
    onInteractionStart?.call();
    _activeCardPointer = pointer;
    recordTapAlignment(context, globalPosition, pointer: pointer);
    final size = MediaQuery.maybeSizeOf(context);

    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      // Never treat a full-window/page shell RenderBox as an origin rect.
      if (size != null &&
          box.size.width >= size.width - 4 &&
          box.size.height >= size.height - 4) {
        return;
      }
      final candidate = box.localToGlobal(Offset.zero) & box.size;
      // If a deeper child already recorded its rect during this pointer-down
      // bubble, do not let an enclosing ancestor overwrite it with a larger box.
      if (_sinceTap.isRunning &&
          _sinceTap.elapsedMilliseconds < 32 &&
          _lastTapRect != null &&
          candidate.width * candidate.height >
              _lastTapRect!.width * _lastTapRect!.height) {
        return;
      }
      Rect visibleRect = candidate;
      if (size != null) {
        visibleRect = visibleRect.intersect(Offset.zero & size);
      }
      RenderObject? ancestor = box.parent;
      while (ancestor != null) {
        if (ancestor is RenderViewportBase) {
          final ancestorBox = ancestor as RenderBox;
          if (ancestorBox.hasSize) {
            final vpRect =
                ancestorBox.localToGlobal(Offset.zero) & ancestorBox.size;
            visibleRect = visibleRect.intersect(vpRect);
          }
        } else if (ancestor is RenderClipRect || ancestor is RenderClipRRect) {
          final ancestorBox = ancestor as RenderBox;
          if (ancestorBox.hasSize) {
            final clipRect =
                ancestorBox.localToGlobal(Offset.zero) & ancestorBox.size;
            visibleRect = visibleRect.intersect(clipRect);
          }
        }
        ancestor = ancestor.parent;
      }

      EdgeInsets clipFractions = EdgeInsets.zero;
      if (candidate.width > 0 && candidate.height > 0 && !visibleRect.isEmpty) {
        final leftFrac = ((visibleRect.left - candidate.left) / candidate.width)
            .clamp(0.0, 1.0);
        final topFrac = ((visibleRect.top - candidate.top) / candidate.height)
            .clamp(0.0, 1.0);
        final rightFrac =
            ((candidate.right - visibleRect.right) / candidate.width).clamp(
              0.0,
              1.0,
            );
        final bottomFrac =
            ((candidate.bottom - visibleRect.bottom) / candidate.height).clamp(
              0.0,
              1.0,
            );

        if (leftFrac > 0.005 ||
            topFrac > 0.005 ||
            rightFrac > 0.005 ||
            bottomFrac > 0.005) {
          clipFractions = EdgeInsets.fromLTRB(
            leftFrac,
            topFrac,
            rightFrac,
            bottomFrac,
          );
        }
      }

      _lastTapRect = candidate;
      _lastTapClipFractions = clipFractions;
      _lastTapCardToken = cardToken;
      _lastTapCornerRadius = cornerRadius;
      _lastTapAllowReverseFlight = allowReverseFlight;
      _sinceTap
        ..reset()
        ..start();
    }
  }
}

/// Lightweight origin-tracking wrapper for non-3D-card tap targets (such as
/// actor avatars or chips) that launch shared-element flights.
class PeekTapAnchor extends StatefulWidget {
  const PeekTapAnchor({
    super.key,
    required this.child,
    this.cornerRadius = AppRadius.value,
    this.allowReverseFlight = true,
  });

  final Widget child;
  final double cornerRadius;
  final bool allowReverseFlight;

  @override
  State<PeekTapAnchor> createState() => _PeekTapAnchorState();
}

/// Simpler slot-aware variant: place [PeekTapAnchorSlot] around the avatar
/// inside a [PeekTapAnchor] so clicking anywhere on the tile records the exact
/// avatar bounds and hides only the avatar during flight.
class PeekTapAnchorScope extends InheritedWidget {
  const PeekTapAnchorScope({
    super.key,
    required this.token,
    required this.avatarKey,
    required super.child,
  });

  final Object token;
  final GlobalKey avatarKey;

  static PeekTapAnchorScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PeekTapAnchorScope>();

  @override
  bool updateShouldNotify(PeekTapAnchorScope oldWidget) =>
      oldWidget.token != token || oldWidget.avatarKey != avatarKey;
}

class _PeekTapAnchorState extends State<PeekTapAnchor> {
  final Object _token = Object();
  final GlobalKey _avatarKey = GlobalKey();

  @override
  void dispose() {
    if (PeekSharedFlight.activeCardToken.value == _token) {
      PeekSharedFlight.activeCardToken.value = null;
      PeekSharedFlight.cardFlightOpacity.value = 1.0;
    }
    super.dispose();
  }

  void _handlePointerDown(PointerDownEvent event) {
    final targetContext = _avatarKey.currentContext ?? context;
    PeekMotionOrigin.recordTap(
      targetContext,
      event.position,
      cardToken: _token,
      pointer: event.pointer,
      cornerRadius: widget.cornerRadius,
      allowReverseFlight: widget.allowReverseFlight,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PeekTapAnchorScope(
      token: _token,
      avatarKey: _avatarKey,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _handlePointerDown,
        child: widget.child,
      ),
    );
  }
}

/// Marks the exact avatar child inside a [PeekTapAnchor] so its rect is measured
/// on tap and hidden during shared avatar flight.
class PeekTapAnchorTarget extends StatelessWidget {
  const PeekTapAnchorTarget({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = PeekTapAnchorScope.maybeOf(context);
    if (scope == null) return child;
    return KeyedSubtree(
      key: scope.avatarKey,
      child: PeekFlightSourceHider(token: scope.token, child: child),
    );
  }
}

/// Broadcasts an incrementing [activationEpoch] whenever a destination tab
/// transitions from inactive to active inside [PeekIndexedTransitionStack],
/// allowing child [PeekStaggeredGridItem]s to replay their 2D wave choreography
/// even when the destination widget tree is kept alive.
class PeekTabTransitionScope extends InheritedWidget {
  const PeekTabTransitionScope({
    super.key,
    required this.activationEpoch,
    required super.child,
  });

  final int activationEpoch;

  static int? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<PeekTabTransitionScope>()
        ?.activationEpoch;
  }

  @override
  bool updateShouldNotify(PeekTabTransitionScope oldWidget) =>
      oldWidget.activationEpoch != activationEpoch;
}

/// 2D Wave Staggered Choreography wrapper for grid and rail items.
///
/// Ripples items in along a diagonal wave (`row * 44ms + col * 26ms`) with
/// optical rack-focus (`blur 6.5px -> 0px`), spring lift (`28px -> 0px`),
/// and spring scale (`0.88 -> 1.015 -> 1.0`).
/// Automatically replays when its enclosing tab is re-entered via [PeekTabTransitionScope],
/// and unwraps all transform/filter layers once settled for zero scroll overhead.
class PeekStaggeredGridItem extends StatefulWidget {
  const PeekStaggeredGridItem({
    super.key,
    required this.index,
    required this.columns,
    required this.child,
    this.horizontal = false,
  });

  final int index;
  final int columns;
  final Widget child;
  final bool horizontal;

  @override
  State<PeekStaggeredGridItem> createState() => _PeekStaggeredGridItemState();
}

class _PeekStaggeredGridItemState extends State<PeekStaggeredGridItem>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Timer? _delayTimer;
  bool _settled = false;
  int? _lastEpoch;
  int _waveToken = 0;

  @override
  void initState() {
    super.initState();
    if (AppMotion.isTest) {
      _settled = true;
      return;
    }

    final controller =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 360),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _settled = true);
          }
        });
    _controller = controller;
    _triggerStaggeredWave(fromInit: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.isTest) return;
    final epoch = PeekTabTransitionScope.maybeOf(context);
    if (_lastEpoch != null && epoch != null && epoch != _lastEpoch) {
      _triggerStaggeredWave(tabReplay: true);
    }
    _lastEpoch = epoch;
  }

  @override
  void didUpdateWidget(covariant PeekStaggeredGridItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (AppMotion.isTest) return;
    if (oldWidget.columns != widget.columns) {
      _triggerStaggeredWave(cascadeSwitch: true);
    }
  }

  void _triggerStaggeredWave({
    bool fromInit = false,
    bool tabReplay = false,
    bool cascadeSwitch = false,
  }) {
    final controller = _controller;
    if (controller == null) return;

    _delayTimer?.cancel();
    final token = ++_waveToken;

    final batchIndex = widget.index;
    final maxAnimated = widget.horizontal ? 8 : 18;
    if ((fromInit && PeekScrollMotion.isActive) || batchIndex >= maxAnimated) {
      _settled = true;
      controller.value = 1.0;
      if (!fromInit && mounted) {
        setState(() {});
      }
      return;
    }

    _settled = false;
    controller.stop();
    controller.value = 0.0;
    if (!fromInit && mounted) {
      setState(() {});
    }

    final cols = widget.columns < 1 ? 1 : widget.columns;
    final leadInMs = tabReplay ? 35 : (fromInit ? 20 : 0);
    final int delayMs;
    if (widget.horizontal) {
      delayMs =
          leadInMs +
          (batchIndex.clamp(0, 7) * (cascadeSwitch ? 18 : 28)).clamp(0, 200);
    } else {
      final row = batchIndex ~/ cols;
      final col = batchIndex % cols;
      final rowDelay = cascadeSwitch ? 18 : 32;
      final colDelay = cascadeSwitch ? 12 : 20;
      delayMs =
          leadInMs +
          ((row * rowDelay) + (col * colDelay)).clamp(
            0,
            cascadeSwitch ? 140 : 220,
          );
    }

    // Start the stagger timer only after the synchronous layout/paint frame
    // completes so heavy shrinkWrap grids never swallow the cascade delays.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || token != _waveToken) return;
      if (delayMs <= 0) {
        controller.forward(from: 0.0);
      } else {
        _delayTimer = Timer(Duration(milliseconds: delayMs), () {
          if (mounted && token == _waveToken) {
            controller.forward(from: 0.0);
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_settled ||
        AppMotion.isTest ||
        _controller == null ||
        MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }

    return AnimatedBuilder(
      animation: _controller!,
      builder: (context, child) {
        final raw = _controller!.value;
        final settled = _settled || raw >= 0.999;
        if (settled) {
          return child!;
        }
        final hidden = raw <= 0.001;
        if (hidden) {
          return Visibility(
            visible: false,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: child!,
          );
        }

        final t = const Cubic(0.20, 0.90, 0.28, 1.0).transform(raw);
        final scale = 0.92 + (0.08 * t);
        final offset = (1.0 - t) * (widget.horizontal ? 24.0 : 28.0);
        final dx = widget.horizontal ? offset : 0.0;
        final dy = widget.horizontal ? 0.0 : offset;
        final matrix = Matrix4.identity()
          ..translateByDouble(dx, dy, 0.0, 1.0)
          ..scaleByDouble(scale, scale, 1.0, 1.0);

        return Transform(
          transform: matrix,
          alignment: Alignment.bottomCenter,
          child: child,
        );
      },
      child: RepaintBoundary(child: widget.child),
    );
  }
}

/// Stage-lit Parallax + Rack-Focus Stack for top-level navigation.
///
/// Choreography per tab switch:
/// 1. The global ambient light wash (`AmbientBackdrop`) starts its color
///    transition immediately — the "stage lighting" moves first;
/// 2. the outgoing page drifts sideways and dissolves at once;
/// 3. the incoming page follows after a [enterDelay] beat, sliding in from
///    the travel direction behind a dip-from-black veil (28% -> 0%) with a
///    `0.97 -> 1.0` depth condensation, while broadcasting
///    [PeekTabTransitionScope] so child grids cascade in on every switch.
class PeekIndexedTransitionStack extends StatefulWidget {
  const PeekIndexedTransitionStack({
    super.key,
    required this.index,
    required this.children,
    this.enterDelay = const Duration(milliseconds: 85),
  }) : assert(children.length > 0),
       assert(index >= 0 && index < children.length);

  final int index;
  final List<Widget> children;

  /// Beat between the outgoing page's exit and the incoming page's entrance,
  /// letting the ambient lighting shift read before the new scene lands.
  final Duration enterDelay;

  @override
  State<PeekIndexedTransitionStack> createState() =>
      _PeekIndexedTransitionStackState();
}

class _PeekIndexedTransitionStackState
    extends State<PeekIndexedTransitionStack> {
  late int _previousIndex;
  int _direction = 1;

  /// Destinations the stack has already shown. A first visit builds a page that
  /// did not exist a frame ago, which is a different cost from re-showing one,
  /// so the trace has to be able to tell them apart.
  late final Set<int> _visited;

  @override
  void initState() {
    super.initState();
    _previousIndex = widget.index;
    _visited = <int>{widget.index};
  }

  @override
  void didUpdateWidget(PeekIndexedTransitionStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index != oldWidget.index) {
      _previousIndex = oldWidget.index;
      _direction = widget.index > _previousIndex ? 1 : -1;
      final firstVisit = _visited.add(widget.index);
      InteractionTraceLog.instance.record('tab_switch', {
        'from': _previousIndex,
        'to': widget.index,
        'firstVisit': firstVisit,
        'children': widget.children.length,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final enterDuration = AppMotion.responsive(
      context,
      const Duration(milliseconds: 300),
    );
    final exitDuration = AppMotion.responsive(
      context,
      const Duration(milliseconds: 120),
    );

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (
            var childIndex = 0;
            childIndex < widget.children.length;
            childIndex++
          )
            _DestinationMotionLayer(
              key: ValueKey('peek-destination-$childIndex'),
              active: childIndex == widget.index,
              direction: _direction,
              enterDuration: enterDuration,
              exitDuration: exitDuration,
              enterDelay: widget.enterDelay,
              child: widget.children[childIndex],
            ),
        ],
      ),
    );
  }
}

class _DestinationMotionLayer extends StatefulWidget {
  const _DestinationMotionLayer({
    super.key,
    required this.active,
    required this.direction,
    required this.enterDuration,
    required this.exitDuration,
    required this.enterDelay,
    required this.child,
  });

  final bool active;
  final int direction;
  final Duration enterDuration;
  final Duration exitDuration;
  final Duration enterDelay;
  final Widget child;

  @override
  State<_DestinationMotionLayer> createState() =>
      _DestinationMotionLayerState();
}

class _DestinationMotionLayerState extends State<_DestinationMotionLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late bool _offstage;
  double _inactiveDx = 32.0;
  double _inactiveScale = 0.97;
  int _activationEpoch = 0;
  int _enterToken = 0;

  /// Whether this layer currently holds a [PeekSharedFlight.beginContentMotion]
  /// reference. The whole page animates under an `Opacity` layer while it does,
  /// so its glass panels stop paying for a backdrop blur they cannot show.
  bool _contentMotionRegistered = false;

  void _setContentMotion(bool active) {
    if (active == _contentMotionRegistered) return;
    _contentMotionRegistered = active;
    if (active) {
      PeekSharedFlight.beginContentMotion();
    } else {
      PeekSharedFlight.endContentMotion();
    }
  }

  /// Keeps the destination's element subtree (and its State) alive across the
  /// transition choreography: the builder re-parents this subtree between a
  /// bare fast path, an Opacity wrapper, and a veil Stack wrapper as the
  /// animation progresses. Without a GlobalKey those re-parents unmount and
  /// recreate the destination's State on every tab switch.
  final GlobalKey _contentKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _offstage = !widget.active;
    _controller = AnimationController(
      vsync: this,
      value: widget.active ? 1.0 : 0.0,
      duration: widget.enterDuration,
      reverseDuration: widget.exitDuration,
    )..addStatusListener(_handleStatusChanged);
  }

  void _handleStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _setContentMotion(false);
    }
    if (status == AnimationStatus.dismissed && !widget.active && mounted) {
      setState(() => _offstage = true);
    }
  }

  @override
  void didUpdateWidget(_DestinationMotionLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = widget.enterDuration;
    _controller.reverseDuration = widget.exitDuration;

    if (widget.active == oldWidget.active) return;

    if (AppMotion.isTest || widget.enterDuration == Duration.zero) {
      _offstage = !widget.active;
      _controller.value = widget.active ? 1.0 : 0.0;
      _setContentMotion(false);
      return;
    }

    if (widget.active) {
      _activationEpoch++;
      _inactiveDx = widget.direction >= 0 ? 32.0 : -32.0;
      _inactiveScale = 0.97;
      _setContentMotion(true);
      final token = ++_enterToken;
      if (widget.enterDelay > Duration.zero) {
        // Stage-lit entrance: keep the incoming tree offstage during the
        // outgoing page's exit beat, then reveal and finish its cold layout one
        // frame before the entrance spring/tween begins at t=0.0.
        Future<void>.delayed(widget.enterDelay, () {
          if (!mounted || !widget.active || token != _enterToken) return;
          if (_offstage) {
            setState(() => _offstage = false);
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || !widget.active || token != _enterToken) return;
            _controller.forward(from: 0.0);
          });
        });
      } else {
        _offstage = false;
        _controller.forward(from: 0.0);
      }
    } else {
      _enterToken++;
      _inactiveDx = widget.direction >= 0 ? -14.0 : 14.0;
      _inactiveScale = 0.985;
      _setContentMotion(true);
      _controller.reverse(from: _controller.value.clamp(0.01, 1.0));
    }
  }

  @override
  void dispose() {
    // Unmounting mid-flight must still release the ref-count cleanly, otherwise
    // every later page would keep its blur paused.
    _setContentMotion(false);
    _controller
      ..removeStatusListener(_handleStatusChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scopedChild = TickerMode(
      key: _contentKey,
      // Keep child tickers alive while the exit transition is still visible,
      // and freeze them once the layer is completely dismissed offstage.
      enabled: widget.active || !_offstage,
      child: PeekTabTransitionScope(
        activationEpoch: _activationEpoch,
        child: RepaintBoundary(child: widget.child),
      ),
    );

    if (AppMotion.isTest || widget.enterDuration == Duration.zero) {
      return Offstage(
        offstage: !widget.active,
        child: IgnorePointer(ignoring: !widget.active, child: scopedChild),
      );
    }

    return Offstage(
      offstage: _offstage,
      child: IgnorePointer(
        ignoring: !widget.active,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final raw = _controller.value;
            if (raw >= 0.999 && widget.active) {
              return child!;
            }

            final t = widget.active
                ? const Cubic(0.26, 0.86, 0.24, 1.0).transform(raw)
                : Curves.easeOutCubic.transform(raw);
            final dx = _inactiveDx * (1.0 - t);
            final scale = _inactiveScale + ((1.0 - _inactiveScale) * t);
            final opacity = widget.active
                ? Curves.easeOutQuad.transform((raw * 2.6).clamp(0.0, 1.0))
                : Curves.easeOutQuad.transform(raw.clamp(0.0, 1.0));
            final content = opacity >= 0.999
                ? child
                : Opacity(opacity: opacity, child: child);
            final matrix = Matrix4.identity()
              ..translateByDouble(dx, 0.0, 0.0, 1.0)
              ..scaleByDouble(scale, scale, 1.0, 1.0);
            Widget transformed = Transform(
              transform: matrix,
              alignment: Alignment.center,
              child: content,
            );
            // Cinematic dip-from-black veil on entrance instead of a gaussian
            // blur: a plain color overlay costs zero raster work, while a
            // blur re-rasterizes the whole page every frame (jank) and fringes
            // the sliding edges (flicker).
            final veilOpacity = widget.active ? (1.0 - t) * 0.28 : 0.0;
            if (veilOpacity > 0.01) {
              transformed = Stack(
                fit: StackFit.passthrough,
                children: [
                  transformed,
                  IgnorePointer(
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: veilOpacity),
                    ),
                  ),
                ],
              );
            }
            return transformed;
          },
          child: scopedChild,
        ),
      ),
    );
  }
}

/// Origin-Anchored Container Morph Page Route.
///
/// Expands directly out of the screen coordinate where the user tapped
/// ([PeekMotionOrigin.lastTapAlignment]) from `scale: 0.44 -> 1.0` with
/// hardware-composited scale, opacity, and container card morphing.
/// When popped, smoothly shrinks right back into the originating card.

/// Aspect ratio of an origin rect, or 0 when it has no height.
double aspectOf(Rect rect) => rect.height <= 0 ? 0 : rect.width / rect.height;

/// --dart-define=PEEK_MOTION_TRACE=true logs which transition a route chose\n/// and why. Kept because it is what finally located two bugs that reading the\n/// code could not: a card's origin rect replaced by its container's, and a\n/// flight frame that cropped for its whole length.\nconst bool _motionTraceEnabled = bool.fromEnvironment('PEEK_MOTION_TRACE');\n\n/// Which transition a route chose and why.
///
/// Writes to `%LOCALAPPDATA%\PEeK\logs\motion_trace.log` so a report from a
/// profile build (which has no console) can say exactly which path an open
/// took, instead of guessing from a description of what it looked like.
/// `--dart-define=PEEK_MOTION_TRACE=true` turns the transition trace back on.
const bool _motionTraceEnabled = bool.fromEnvironment('PEEK_MOTION_TRACE');

void peekMotionTrace(String message) {
  // Off unless asked for: this runs once per frame of every route transition,
  // and a synchronous append per frame is not something to ship by accident.
  if (!_motionTraceEnabled) return;
  try {
    final root = Platform.environment['LOCALAPPDATA'];
    if (root == null) return;
    final dir = Directory('$root\\PEeK\\logs');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    File('${dir.path}\\motion_trace.log').writeAsStringSync(
      '${DateTime.now().toIso8601String()} $message\n',
      mode: FileMode.append,
      flush: false,
    );
  } catch (_) {
    // Instrumentation must never break navigation.
  }
}

class PeekSpatialPageRoute<T> extends PageRouteBuilder<T> {
  PeekSpatialPageRoute({
    required WidgetBuilder builder,
    super.settings,
    Alignment? originAlignment,
    Rect? originRect,
    EdgeInsets? originClipFractions,
    Object? originCardToken,
    Rect Function(Size screen)? destination,
    Widget? sharedPoster,
    Widget? sourceArtwork,
    bool forceTransitionInTest = false,
    super.transitionDuration = AppMotion.spatial,
    super.reverseTransitionDuration = AppMotion.spatialReverse,
  }) : super(
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
         transitionsBuilder: _createTransitionsBuilder(
           originAlignment: originAlignment,
           originRect: originRect,
           originClipFractions: originClipFractions,
           originCardToken: originCardToken,
           destination: destination,
           sharedPoster: sharedPoster,
           sourceArtwork: sourceArtwork,
           forceTransitionInTest: forceTransitionInTest,
         ),
       );

  static RouteTransitionsBuilder _createTransitionsBuilder({
    required Alignment? originAlignment,
    required Rect? originRect,
    required EdgeInsets? originClipFractions,
    required Object? originCardToken,
    required Rect Function(Size screen)? destination,
    required Widget? sharedPoster,
    required Widget? sourceArtwork,
    required bool forceTransitionInTest,
  }) {
    var didLogRoute = false;
    return (context, animation, secondaryAnimation, child) {
      if (AppMotion.isTest && !forceTransitionInTest) return child;

      final anchor = originAlignment ?? PeekMotionOrigin.lastTapAlignment;
      final resolvedOriginRect = originRect ?? PeekMotionOrigin.lastTapRect;
      final resolvedClipFractions =
          originClipFractions ?? PeekMotionOrigin.lastTapClipFractions;

      // A card is only allowed to fly when it is the same shape as the
      // poster slot. Anything else has to change the frame's aspect, and
      // `BoxFit.cover` answers that by cropping the artwork for the whole
      // flight — then the crop has to disappear at the end, which reads as
      // the poster snapping into place. Those origins keep the zoom.
      final canAnchorMorph =
          _transitionStyle == 'anchor' && resolvedOriginRect != null;

      if (!didLogRoute) {
        didLogRoute = true;
        final double aspect = resolvedOriginRect == null
            ? -1
            : aspectOf(resolvedOriginRect);
        peekMotionTrace(
          'route anchor=$canAnchorMorph style=$_transitionStyle '
          'origin=$resolvedOriginRect aspect=${aspect.toStringAsFixed(3)} '
          'dest=${destination != null}',
        );
      }
      if (canAnchorMorph) {
        return PeekAnchorMorphTransition(
          animation: animation,
          secondaryAnimation: secondaryAnimation,
          originRect: resolvedOriginRect,
          originClipFractions: resolvedClipFractions,
          originCardToken: originCardToken ?? PeekMotionOrigin.lastTapCardToken,
          destination: destination ?? (s) => Offset.zero & s,
          poster: sharedPoster,
          source: sourceArtwork,
          child: child,
        );
      }

      return PeekSpatialTransition(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        originAlignment: anchor,
        child: child,
      );
    };
  }
}

/// `--dart-define=PEEK_ROUTE=zoom` restores the previous scale-based transition,
/// so both can be profiled and compared on the same machine.
const String _transitionStyle = String.fromEnvironment(
  'PEEK_ROUTE',
  defaultValue: 'anchor',
);

/// Hardware-composited container morph transition for [PeekSpatialPageRoute].
class PeekSpatialTransition extends StatefulWidget {
  const PeekSpatialTransition({
    super.key,
    required this.animation,
    required this.secondaryAnimation,
    required this.originAlignment,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Alignment originAlignment;
  final Widget child;

  @override
  State<PeekSpatialTransition> createState() => _PeekSpatialTransitionState();
}

class _PeekSpatialTransitionState extends State<PeekSpatialTransition> {
  late final CurvedAnimation _enterCurved;
  late final CurvedAnimation _fadeCurved;
  late final CurvedAnimation _secCurved;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _secScaleAnimation;
  late final Animation<double> _secScrimAnimation;

  /// Corner radius of the incoming page while it is still smaller than the
  /// window; it reaches zero at [clipSettle] of the transition.
  static const double startRadius = 16;
  static const double clipSettle = 0.45;

  bool _transitionActive = false;

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_syncTransitionStatus);
    _syncTransitionStatus(widget.animation.status);

    _enterCurved = CurvedAnimation(
      parent: widget.animation,
      // No overshoot and a much shorter travel: 0.86 reads as "this container
      // opened", where 0.44 read as "a thumbnail flew in" (2.3x growth).
      curve: const Cubic(0.2, 0.9, 0.2, 1.0),
      reverseCurve: const Cubic(0.32, 0.0, 0.22, 1.0),
    );

    _fadeCurved = CurvedAnimation(
      parent: widget.animation,
      // Opacity finishes with the scale instead of lagging behind it: a page
      // that is already opaque but still moving reads as unaligned.
      curve: const Interval(0.0, 0.5, curve: Curves.easeOutCubic),
      reverseCurve: const Interval(0.15, 1.0, curve: Curves.easeInCubic),
    );

    _secCurved = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: PeekCurves.depthRecess,
      reverseCurve: PeekCurves.spatialEnter,
    );

    _scaleAnimation = Tween<double>(
      begin: 0.86,
      end: 1.0,
    ).animate(_enterCurved);
    _secScaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.96,
    ).animate(_secCurved);
    // 0.48 nearly blacks the source page out; 0.30 reads as "one layer back".
    _secScrimAnimation = Tween<double>(
      begin: 0.0,
      end: 0.30,
    ).animate(_secCurved);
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
      PeekSharedFlight.beginRouteTransition(source: 'spatial');
    } else {
      PeekSharedFlight.endRouteTransition();
    }
  }

  @override
  void didUpdateWidget(PeekSpatialTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeStatusListener(_syncTransitionStatus);
      widget.animation.addStatusListener(_syncTransitionStatus);
      _syncTransitionStatus(widget.animation.status);
    }
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_syncTransitionStatus);
    _setTransitionActive(false);
    _enterCurved.dispose();
    _fadeCurved.dispose();
    _secCurved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primary = ScaleTransition(
      scale: _scaleAnimation,
      alignment: widget.originAlignment,
      child: FadeTransition(
        opacity: _fadeCurved,
        child: RepaintBoundary(
          // The corner radius animates to zero instead of swapping the clip
          // widget out at the end: dropping `ClipRRect` for `Clip.none` forces
          // a full-page re-raster on completion, measured at 142 ms.
          child: AnimatedBuilder(
            animation: widget.animation,
            builder: (context, child) {
              final raw = widget.animation.value;
              if (raw >= 0.999) return child!;
              final progress = (raw / clipSettle).clamp(0.0, 1.0);
              final radius = startRadius * (1.0 - progress);
              return Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.52 * (1.0 - raw)),
                      blurRadius: 32,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  clipBehavior: Clip.antiAlias,
                  child: child,
                ),
              );
            },
            child: widget.child,
          ),
        ),
      ),
    );

    return ScaleTransition(
      scale: _secScaleAnimation,
      alignment: Alignment.center,
      child: Stack(
        fit: StackFit.expand,
        children: [
          primary,
          AnimatedBuilder(
            animation: _secCurved,
            builder: (context, scrim) {
              if (widget.secondaryAnimation.value <= 0.001) {
                return const SizedBox.shrink();
              }
              return scrim!;
            },
            child: FadeTransition(
              opacity: _secScrimAnimation,
              child: const IgnorePointer(
                child: ColoredBox(color: Colors.black),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Backwards-compatible alias for [PeekSpatialPageRoute].
typedef Peek3DPageRoute<T> = PeekSpatialPageRoute<T>;

/// Configuration for gliding an origin avatar smoothly into a destination page
/// slot inside [PeekPageRoute].
class PeekAvatarFlightConfig {
  const PeekAvatarFlightConfig({
    required this.originRect,
    required this.destination,
    required this.avatar,
    this.originCornerRadius = AppRadius.value,
    this.destinationCornerRadius = AppRadius.value,
    this.originCardToken,
    this.allowReverseFlight = true,
  });

  final Rect originRect;
  final Rect Function(Size screen, EdgeInsets safePadding) destination;
  final Widget avatar;
  final double originCornerRadius;
  final double destinationCornerRadius;
  final Object? originCardToken;
  final bool allowReverseFlight;
}

/// Z-axis floating Glass Stage page route for secondary & utility destinations,
/// with optional source-avatar continuity flight (Scheme C).
class PeekPageRoute<T> extends PageRouteBuilder<T> {
  PeekPageRoute({
    required WidgetBuilder builder,
    super.settings,
    this.avatarFlight,
    super.transitionDuration = const Duration(milliseconds: 320),
    super.reverseTransitionDuration = const Duration(milliseconds: 240),
  }) : super(
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
         transitionsBuilder: (context, animation, secondaryAnimation, child) {
           if (AppMotion.isTest) return child;
           return _PeekGlassStageTransition(
             animation: animation,
             secondaryAnimation: secondaryAnimation,
             avatarFlight: avatarFlight,
             child: child,
           );
         },
       );

  final PeekAvatarFlightConfig? avatarFlight;
}

class _PeekGlassStageTransition extends StatefulWidget {
  const _PeekGlassStageTransition({
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
    this.avatarFlight,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final PeekAvatarFlightConfig? avatarFlight;
  final Widget child;

  @override
  State<_PeekGlassStageTransition> createState() =>
      _PeekGlassStageTransitionState();
}

class _PeekGlassStageTransitionState extends State<_PeekGlassStageTransition> {
  late CurvedAnimation _enterCurved;
  late CurvedAnimation _fadeCurved;
  late CurvedAnimation _secCurved;
  final GlobalKey _stageChildKey = GlobalKey();
  final ValueNotifier<bool> _flying = ValueNotifier<bool>(false);
  final ValueNotifier<double> _scrollOffset = ValueNotifier<double>(0.0);
  Size? _lastScreenSize;
  EdgeInsets _lastSafePadding = EdgeInsets.zero;

  static const double _handOffStart = 0.86;
  static const double _startRadius = 22.0;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    widget.animation.addListener(_syncFlying);
    _scrollOffset.addListener(_onScrollOffsetChanged);
    _syncFlying();
  }

  void _initAnimations() {
    _enterCurved = CurvedAnimation(
      parent: widget.animation,
      curve: PeekCurves.spatialEnter,
      reverseCurve: const Cubic(0.32, 0.0, 0.22, 1.0),
    );
    _fadeCurved = CurvedAnimation(
      parent: widget.animation,
      curve: const Interval(0.0, 0.58, curve: Curves.easeOutCubic),
      reverseCurve: const Interval(0.18, 1.0, curve: Curves.easeInCubic),
    );
    _secCurved = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: PeekCurves.depthRecess,
      reverseCurve: PeekCurves.spatialEnter,
    );
  }

  void _disposeAnimations() {
    _enterCurved.dispose();
    _fadeCurved.dispose();
    _secCurved.dispose();
  }

  @override
  void didUpdateWidget(_PeekGlassStageTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeListener(_syncFlying);
      widget.animation.addListener(_syncFlying);
    }
    if (oldWidget.animation != widget.animation ||
        oldWidget.secondaryAnimation != widget.secondaryAnimation) {
      _disposeAnimations();
      _initAnimations();
    }
    _syncFlying();
  }

  @override
  void dispose() {
    widget.animation.removeListener(_syncFlying);
    _scrollOffset.removeListener(_onScrollOffsetChanged);
    final token = widget.avatarFlight?.originCardToken;
    if (token != null && PeekSharedFlight.activeCardToken.value == token) {
      PeekSharedFlight.activeCardToken.value = null;
      PeekSharedFlight.cardFlightOpacity.value = 1.0;
    }
    _flying.dispose();
    _scrollOffset.dispose();
    _disposeAnimations();
    super.dispose();
  }

  void _onScrollOffsetChanged() {
    if (widget.animation.status == AnimationStatus.reverse) {
      _syncFlying();
    }
  }

  bool _computeReverseScrolledOut([Size? screen, EdgeInsets? padding]) {
    final flight = widget.avatarFlight;
    if (flight == null || widget.animation.status != AnimationStatus.reverse) {
      return false;
    }
    final effectiveScreen = screen ?? _lastScreenSize;
    if (effectiveScreen == null) {
      return _scrollOffset.value > 140.0;
    }
    final shifted = flight
        .destination(effectiveScreen, padding ?? _lastSafePadding)
        .shift(Offset(0.0, -_scrollOffset.value));
    return shifted.bottom <= 24.0;
  }

  double _computeSourceOpacity({required double raw, required bool isReverse}) {
    if (isReverse) {
      if (raw <= 0.02) return 1.0;
      if (raw >= 0.20) return 0.0;
      final t = ((0.20 - raw) / 0.18).clamp(0.0, 1.0);
      return t * t * (3 - 2 * t);
    } else {
      if (raw >= 0.22) return 0.0;
      final t = ((0.22 - raw) / 0.22).clamp(0.0, 1.0);
      return t * t * (3 - 2 * t);
    }
  }

  double _computeFlyerOpacity({required double raw, required bool isReverse}) {
    if (isReverse) {
      if (raw <= 0.02) return 0.0;
      if (raw > _handOffStart) {
        final t = ((0.999 - raw) / (0.999 - _handOffStart)).clamp(0.0, 1.0);
        return t * t * (3 - 2 * t);
      }
      if (raw >= 0.18) return 1.0;
      final t = ((raw - 0.02) / 0.16).clamp(0.0, 1.0);
      return t * t * (3 - 2 * t);
    } else {
      if (raw < _handOffStart) return 1.0;
      final t = ((0.999 - raw) / (0.999 - _handOffStart)).clamp(0.0, 1.0);
      return t * t * (3 - 2 * t);
    }
  }

  void _syncFlying() {
    final flight = widget.avatarFlight;
    if (flight == null) {
      if (_flying.value) _flying.value = false;
      return;
    }

    final raw = widget.animation.value;
    final isReverse = widget.animation.status == AnimationStatus.reverse;
    final scrolledOut = _computeReverseScrolledOut();
    final canFly = !isReverse || (flight.allowReverseFlight && !scrolledOut);
    final flying = canFly && raw < _handOffStart;
    if (_flying.value != flying) {
      _flying.value = flying;
    }

    final token = flight.originCardToken;
    if (token != null) {
      final activeInAir =
          raw < 0.999 &&
          canFly &&
          (raw > 0.001 || widget.animation.status == AnimationStatus.forward);
      if (activeInAir) {
        if (PeekSharedFlight.activeCardToken.value != token) {
          PeekSharedFlight.activeCardToken.value = token;
        }
        final cardOpacity = _computeSourceOpacity(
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
    final flight = widget.avatarFlight;
    final safePadding = MediaQuery.paddingOf(context);
    _lastSafePadding = safePadding;

    final scopedChild = PeekSharedFlight(
      key: _stageChildKey,
      flying: _flying,
      routeAnimation: widget.animation,
      scrollOffset: _scrollOffset,
      child: RepaintBoundary(child: widget.child),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final screen = Size(constraints.maxWidth, constraints.maxHeight);
        _lastScreenSize = screen;

        return AnimatedBuilder(
          animation: Listenable.merge([widget.animation, _secCurved]),
          builder: (context, child) {
            final raw = widget.animation.value;
            final secVal = _secCurved.value;
            if (raw >= 0.999 && secVal <= 0.001) {
              return child!;
            }

            final isReverse =
                widget.animation.status == AnimationStatus.reverse;
            final t = _enterCurved.value;
            final fade = _fadeCurved.value.clamp(0.0, 1.0);

            Widget stage = child!;
            if (raw < 0.999) {
              final scale = 0.92 + (0.08 * t);
              final dy = (1.0 - t) * 22.0;
              final radiusProgress = (raw / 0.65).clamp(0.0, 1.0);
              final radius = _startRadius * (1.0 - radiusProgress);
              final borderAlpha = 0.22 * (1.0 - t).clamp(0.0, 1.0);

              stage = Transform.translate(
                offset: Offset(0.0, dy),
                child: Transform.scale(
                  scale: scale,
                  alignment: Alignment.center,
                  child: Opacity(
                    opacity: fade,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(radius),
                        border: borderAlpha > 0.005
                            ? Border.all(
                                color: Colors.white.withValues(
                                  alpha: borderAlpha,
                                ),
                                width: 1.2,
                              )
                            : null,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: 0.48 * (1.0 - raw * 0.4),
                            ),
                            blurRadius: 28,
                            spreadRadius: 1,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(radius),
                        clipBehavior: radius < 0.5 ? Clip.none : Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // Deep obsidian wash stops transparent subpages from
                            // bleeding underlying cards through while sliding in.
                            const ColoredBox(color: Color(0xE60A0F1D)),
                            stage,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }

            if (secVal > 0.001) {
              final recessScale = 1.0 - (secVal * 0.045);
              stage = Transform.scale(
                scale: recessScale,
                alignment: Alignment.center,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    stage,
                    IgnorePointer(
                      child: ColoredBox(
                        color: Colors.black.withValues(
                          alpha: (secVal * 0.42).clamp(0.0, 1.0),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

            final scrolledOut = _computeReverseScrolledOut(screen, safePadding);
            final canFly =
                flight != null &&
                raw < 0.999 &&
                (!isReverse ||
                    (flight.allowReverseFlight && !scrolledOut && raw > 0.02));
            if (!canFly) {
              return stage;
            }

            final flyerOpacity = _computeFlyerOpacity(
              raw: raw,
              isReverse: isReverse,
            );
            if (flyerOpacity <= 0.001) {
              return stage;
            }

            final spatialT = isReverse
                ? 1.0 - const Cubic(0.22, 0.70, 0.20, 1.0).transform(1.0 - raw)
                : PeekCurves.spatialEnter.transform(raw);
            final baseDest = flight.destination(screen, safePadding);
            final dest = isReverse && _scrollOffset.value > 0.5
                ? baseDest.shift(Offset(0.0, -_scrollOffset.value))
                : baseDest;
            final currentRect =
                Rect.lerp(flight.originRect, dest, spatialT) ?? dest;
            final currentRadius =
                ui.lerpDouble(
                  flight.originCornerRadius,
                  flight.destinationCornerRadius,
                  spatialT,
                ) ??
                flight.destinationCornerRadius;

            return Stack(
              fit: StackFit.expand,
              children: [
                stage,
                Positioned.fromRect(
                  key: const ValueKey('peek-avatar-flyer'),
                  rect: currentRect,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: flyerOpacity,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(currentRadius),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.36),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(currentRadius),
                          clipBehavior: Clip.antiAlias,
                          child: flight.avatar,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
          child: scopedChild,
        );
      },
    );
  }
}

/// Cinema Theater Mode Page Route for entering full-screen media playback.
///
/// Features a theatrical curtain dissolve into pitch black, gentle aperture expansion,
/// and zero distracting chrome jumps.
class TheatricalIrisPageRoute<T> extends PageRouteBuilder<T> {
  TheatricalIrisPageRoute({
    required WidgetBuilder builder,
    super.settings,
    super.transitionDuration = const Duration(milliseconds: 380),
    super.reverseTransitionDuration = const Duration(milliseconds: 280),
  }) : super(
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
         transitionsBuilder: (context, animation, secondaryAnimation, child) {
           if (AppMotion.isTest) return child;
           return _TheatricalIrisTransition(
             animation: animation,
             secondaryAnimation: secondaryAnimation,
             child: child,
           );
         },
       );
}

class _TheatricalIrisTransition extends StatefulWidget {
  const _TheatricalIrisTransition({
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  @override
  State<_TheatricalIrisTransition> createState() =>
      _TheatricalIrisTransitionState();
}

class _TheatricalIrisTransitionState extends State<_TheatricalIrisTransition> {
  late CurvedAnimation _enterCurved;
  late CurvedAnimation _secCurved;

  @override
  void initState() {
    super.initState();
    _initAnimations();
  }

  void _initAnimations() {
    _enterCurved = CurvedAnimation(
      parent: widget.animation,
      curve: PeekCurves.cinemaFade,
      reverseCurve: Curves.easeInQuad,
    );
    _secCurved = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: PeekCurves.depthRecess,
      reverseCurve: PeekCurves.spatialEnter,
    );
  }

  void _disposeAnimations() {
    _enterCurved.dispose();
    _secCurved.dispose();
  }

  @override
  void didUpdateWidget(_TheatricalIrisTransition oldWidget) {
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
    final current = ColoredBox(
      color: Colors.black,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.94, end: 1.0).animate(_enterCurved),
        child: FadeTransition(
          opacity: _enterCurved,
          child: RepaintBoundary(child: widget.child),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _secCurved,
      builder: (context, currentChild) {
        final secVal = _secCurved.value;
        if (secVal <= 0.001) return currentChild!;

        return Stack(
          fit: StackFit.expand,
          children: [
            currentChild!,
            IgnorePointer(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: secVal * 0.5),
              ),
            ),
          ],
        );
      },
      child: current,
    );
  }
}

/// Function aliases for smooth dialogs and sheets.
const peekShow3DDialog = peekShowDialog;
const peekShow3DSheet = peekShowSheet;

/// Shows a modal dialog with VisionOS frosted glass micro-bounce transition.
Future<T?> peekShowDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0xB8000000),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (context, animation, secondaryAnimation) => builder(context),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      if (AppMotion.isTest) return child;
      return _PeekDialogTransition(animation: animation, child: child);
    },
  );
}

class _PeekDialogTransition extends StatefulWidget {
  const _PeekDialogTransition({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  State<_PeekDialogTransition> createState() => _PeekDialogTransitionState();
}

class _PeekDialogTransitionState extends State<_PeekDialogTransition> {
  late CurvedAnimation _curvedAnimation;

  @override
  void initState() {
    super.initState();
    _curvedAnimation = CurvedAnimation(
      parent: widget.animation,
      curve: PeekCurves.springSnap,
      reverseCurve: Curves.easeInCubic,
    );
  }

  @override
  void didUpdateWidget(_PeekDialogTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      _curvedAnimation.dispose();
      _curvedAnimation = CurvedAnimation(
        parent: widget.animation,
        curve: PeekCurves.springSnap,
        reverseCurve: Curves.easeInCubic,
      );
    }
  }

  @override
  void dispose() {
    _curvedAnimation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.animation,
      builder: (context, child) {
        final val = _curvedAnimation.value;
        final scale = 0.88 + (val * 0.12);
        final dy = (1.0 - val) * 18.0;
        final opacity = widget.animation.value.clamp(0.0, 1.0);

        return Transform.translate(
          offset: Offset(0.0, dy),
          child: Transform.scale(
            scale: scale,
            child: Opacity(opacity: opacity, child: child),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Shows a bottom sheet panel with velvety spring slide transition and cascading depth awareness.
Future<T?> peekShowSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  bool isScrollControlled = true,
  ShapeBorder? shape,
  double? elevation,
  Clip? clipBehavior,
  bool barrierDismissible = true,
}) {
  if (AppMotion.isTest) {
    return showModalBottomSheet<T>(
      context: context,
      backgroundColor: backgroundColor ?? Colors.transparent,
      elevation: elevation ?? 0,
      shape: shape ?? const RoundedRectangleBorder(side: BorderSide.none),
      clipBehavior: clipBehavior ?? Clip.none,
      isScrollControlled: isScrollControlled,
      isDismissible: barrierDismissible,
      builder: builder,
    );
  }

  return Navigator.of(context).push<T>(
    PeekCascadingSheetRoute<T>(
      builder: builder,
      barrierDismissible: barrierDismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    ),
  );
}
