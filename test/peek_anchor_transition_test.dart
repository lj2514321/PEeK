import 'package:embyplayer/src/app/theme.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 2:3 card in a grid, and the 2:3 poster slot a detail page reserves for it.
/// Same aspect on purpose: that is the case the flight is allowed to run in, and
/// it is what makes the scale uniform.
const Rect _card = Rect.fromLTWH(140, 220, 156, 234);
const Rect _slot = Rect.fromLTWH(68, 76, 360, 540);

void main() {
  testWidgets('the artwork starts exactly on the pressed card', (tester) async {
    final controller = await _pump(tester);

    controller.value = 0;
    await tester.pump();

    _expectRect(_paintedRect(tester), _card);
  });

  testWidgets('the artwork travels to the poster slot', (tester) async {
    final controller = await _pump(tester);

    controller.value = 0.99;
    await tester.pump();

    _expectRect(_paintedRect(tester), _slot, tolerance: 2);
  });

  testWidgets('the flight grows monotonically and never leaves 2:3', (
    tester,
  ) async {
    final controller = await _pump(tester);
    final widths = <double>[];
    final distances = <double>[];

    for (final raw in const [0.0, 0.25, 0.5, 0.75, 0.95]) {
      controller.value = raw;
      await tester.pump();
      final painted = _paintedRect(tester);
      widths.add(painted.width);
      distances.add((painted.center - _slot.center).distance);
      expect(
        painted.width / painted.height,
        closeTo(2 / 3, 0.005),
        reason: 'a uniform scale must keep the card aspect ratio at $raw',
      );
    }

    for (var i = 1; i < widths.length; i++) {
      expect(widths[i], greaterThan(widths[i - 1]));
      expect(distances[i], lessThan(distances[i - 1]));
    }
  });

  testWidgets('the page keeps its slot but stops painting it while flying', (
    tester,
  ) async {
    final controller = await _pump(tester);

    controller.value = 0.3;
    await tester.pump();
    expect(_slotOpacity(tester), 0);

    controller.value = 1;
    await tester.pump();
    expect(_slotOpacity(tester), 1);
  });

  testWidgets('the page fades in behind the flight', (tester) async {
    final controller = await _pump(tester);

    controller.value = 0;
    await tester.pump();
    expect(_pageOpacity(tester), 0);

    controller.value = 0.3;
    await tester.pump();
    final mid = _pageOpacity(tester)!;
    expect(mid, greaterThan(0));
    expect(mid, lessThan(1));

    controller.value = 0.62;
    await tester.pump();
    // Fully faded in by the end of the window, where the layer is dropped
    // entirely rather than kept as an `Opacity(1)`.
    expect(_pageOpacity(tester), 1.0);
  });

  testWidgets('mid-flight the page is dimmed by a veil, not an opacity layer', (
    tester,
  ) async {
    final controller = await _pump(tester);

    controller.value = 0.3;
    await tester.pump();

    // A fractional Opacity here would put the whole page inside a saveLayer that
    // is re-composited every frame of the flight. The equivalent veil is a
    // single solid rect.
    final opacity = tester.widget<Opacity>(
      find
          .ancestor(
            of: find.byKey(const Key('page-bg')),
            matching: find.byType(Opacity),
          )
          .first,
    );
    expect(
      opacity.opacity,
      1.0,
      reason:
          'the anchored page must not sit inside a fractional opacity layer',
    );

    final veil = find.byKey(const Key('page-veil'));
    expect(veil, findsOneWidget);
    final veilAlpha = tester.widget<ColoredBox>(veil).color.a;
    expect(veilAlpha, greaterThan(0));
    expect(veilAlpha, lessThan(1));

    // Veil and opacity must describe the same picture.
    final expected = ((0.3 - 0.08) / (0.62 - 0.08)).clamp(0.0, 1.0);
    expect(
      _pageOpacity(tester)!,
      closeTo(expected * expected * (3 - 2 * expected), 1e-6),
    );
  });

  testWidgets('settling neutralises every flight layer', (tester) async {
    final controller = await _pump(tester);

    controller.value = 1;
    await tester.pump();

    expect(find.byKey(const Key('flyer')), findsNothing);
    expect(_pageOpacity(tester), 1.0);
  });

  testWidgets('a page without artwork still fades in', (tester) async {
    final controller = await _pump(tester, withPoster: false);

    controller.value = 0.0;
    await tester.pump();

    expect(find.byKey(const Key('flyer')), findsNothing);
    expect(_pageOpacity(tester), 0);
  });

  testWidgets('publishes activeCardToken while flying and clears on settle', (
    tester,
  ) async {
    final token = Object();
    final controller = await _pump(tester, originCardToken: token);

    controller.value = 0.25;
    await tester.pump();
    expect(PeekSharedFlight.activeCardToken.value, same(token));

    controller.value = 1.0;
    await tester.pump();
    expect(PeekSharedFlight.activeCardToken.value, isNull);
  });

  testWidgets('clips incoming page container from card rect to full window', (
    tester,
  ) async {
    final controller = await _pump(tester);

    controller.value = 0.0;
    await tester.pump();
    final startClip = _pageClipRect(tester)!;
    _expectRect(startClip.outerRect, _card);

    controller.value = 0.35;
    await tester.pump();
    final midClip = _pageClipRect(tester)!;
    expect(midClip.width, greaterThan(_card.width));
    expect(midClip.width, lessThan(800));

    controller.value = 0.72;
    await tester.pump();
    final lateClip = _pageClipRect(tester)!;
    expect(lateClip.width, greaterThan(midClip.width));
    expect(lateClip.tlRadiusX, closeTo(AppRadius.value, 0.1));

    controller.value = 1.0;
    await tester.pump();
    expect(_pageClipRect(tester), isNull);
  });

  testWidgets(
    'reverse flight shifts destination by scrollOffset and collapses container back to card when scrolled far',
    (tester) async {
      final controller = await _pump(tester);
      controller.value = 1.0;
      await tester.pump();

      final pageContext = tester.element(find.byKey(const Key('page-bg')));
      final scrollNotifier = PeekSharedFlight.scrollOffsetOf(pageContext)!;
      scrollNotifier.value = 100.0;

      // Begin reversing from 1.0 towards 0.0.
      controller.animateBack(0.0, duration: const Duration(milliseconds: 300));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3));

      final reverseStart = _paintedRect(tester);
      expect(reverseStart.top, closeTo(_slot.top - 100.0, 12.0));

      // At 360px scroll, the 540px poster (_slot.bottom = 616) is still 256px
      // visible on screen, so the flyer remains active.
      scrollNotifier.value = 360.0;
      await tester.pump(const Duration(milliseconds: 30));
      expect(find.byKey(const Key('flying-poster-box')), findsOneWidget);

      // Once scrolled past the poster bottom (650 > 616 - 24), the hero flyer
      // yields to the container-cover retract, which keeps collapsing to _card.
      scrollNotifier.value = 650.0;
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.byKey(const Key('flying-poster-box')), findsNothing);
      expect(_slotOpacity(tester), 1);
      expect(find.byKey(const Key('scrolled-cover-box')), findsOneWidget);
      final clip = _pageClipRect(tester);
      expect(clip, isNotNull);
      expect(clip!.width, lessThan(800));
      controller.stop();
    },
  );

  testWidgets(
    'handoff between page slot and flyer leaves no blank gap at [0.90, 0.999]',
    (tester) async {
      final controller = await _pump(tester);

      // Forward arrival: at 0.95, page poster is already visible underneath while
      // the flyer cross-fades out over it.
      controller.value = 0.95;
      await tester.pump();
      expect(_slotOpacity(tester), 1);
      expect(find.byKey(const Key('flying-poster-box')), findsOneWidget);

      // Reverse departure: at 0.95, page poster stays visible while flyer
      // fades in on top; by 0.85 flyer owns the slot and page poster hides.
      controller.value = 1.0;
      await tester.pump();
      controller.reverse(from: 1.0);
      controller.value = 0.95;
      await tester.pump();
      expect(_slotOpacity(tester), 1);
      expect(find.byKey(const Key('flying-poster-box')), findsOneWidget);

      controller.value = 0.85;
      await tester.pump();
      expect(_slotOpacity(tester), 0);
      expect(find.byKey(const Key('flying-poster-box')), findsOneWidget);
    },
  );

  testWidgets(
    'reverse transition collapses container clip and border smoothly back onto originRect',
    (tester) async {
      final controller = await _pump(tester);
      controller.value = 1.0;
      await tester.pump();

      controller.reverse(from: 1.0);
      controller.value = 0.70;
      await tester.pump();
      final earlyClip = _pageClipRect(tester)!;
      expect(earlyClip.width, lessThan(800));
      expect(earlyClip.width, greaterThan(_card.width));
      expect(find.byKey(const ValueKey('anchor-border')), findsOneWidget);
      expect(find.byKey(const ValueKey('anchor-shadow')), findsOneWidget);

      controller.value = 0.15;
      await tester.pump();
      final lateClip = _pageClipRect(tester)!;
      expect(lateClip.width, lessThan(earlyClip.width));
      expect(
        (lateClip.center - _card.center).distance,
        lessThan((earlyClip.center - _card.center).distance),
      );
      expect(find.byKey(const ValueKey('anchor-border')), findsOneWidget);
    },
  );

  testWidgets(
    'ancestor shell pointer-down does not overwrite card originRect with full-window rect',
    (tester) async {
      final cardToken = Object();
      late BuildContext shellContext;
      late BuildContext cardContext;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(1280, 800)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Builder(
              builder: (context) {
                shellContext = context;
                return SizedBox(
                  width: 1280,
                  height: 800,
                  child: Stack(
                    children: [
                      Positioned(
                        left: 140,
                        top: 220,
                        width: 156,
                        height: 234,
                        child: Builder(
                          builder: (c) {
                            cardContext = c;
                            return const SizedBox.expand();
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );

      // Child card records its tap first, then event bubbles up to shell.
      PeekMotionOrigin.recordTap(
        cardContext,
        const Offset(200, 300),
        cardToken: cardToken,
      );
      PeekMotionOrigin.recordTapAlignment(shellContext, const Offset(200, 300));
      PeekMotionOrigin.recordTap(shellContext, const Offset(200, 300));

      expect(PeekMotionOrigin.lastTapRect, _card);
      expect(PeekMotionOrigin.lastTapCardToken, same(cardToken));
    },
  );

  testWidgets(
    'poster flight works seamlessly for 16:9 cards with aspect crop and settles in slot',
    (tester) async {
      // 16:9 card: 320x180
      const bannerRect = Rect.fromLTWH(140, 220, 320, 180);
      final controller = await _pump(
        tester,
        withPoster: true,
        originRect: bannerRect,
      );

      // Frame 0: the flying frame is the card itself again, so the motion grows
      // out of the pressed widget. It crops a 2:3 poster into a 16:9 frame, and
      // that is covered by blending the card's own still in at the start.
      controller.value = 0.0;
      await tester.pump();
      final startRect = _paintedRect(tester);
      expect(startRect.center.dx, closeTo(bannerRect.center.dx, 1.0));
      expect(startRect.center.dy, closeTo(bannerRect.center.dy, 1.0));
      expect(startRect.width, closeTo(bannerRect.width, 1.5));
      expect(_slotOpacity(tester), 0);

      // Mid-flight: the frame grows towards the slot
      controller.value = 0.5;
      await tester.pump();
      final midRect = _paintedRect(tester);
      expect(midRect.width, greaterThan(startRect.width));
      expect(_slotOpacity(tester), 0);

      // Settled: lands in slot and slot is revealed
      controller.value = 1.0;
      await tester.pump();
      expect(find.byKey(const Key('flyer')), findsNothing);
      expect(_slotOpacity(tester), 1);
    },
  );

  testWidgets(
    'expanding container maintains uniform AppRadius.value for wide banners and cards',
    (tester) async {
      // 16:9 banner: 320x180
      const bannerRect = Rect.fromLTWH(40, 60, 320, 180);
      final controller = await _pump(
        tester,
        withPoster: false,
        originRect: bannerRect,
      );

      for (final raw in const [0.0, 0.25, 0.50, 0.72]) {
        controller.value = raw;
        await tester.pump();
        final clip = _pageClipRect(tester)!;
        expect(
          clip.tlRadiusX,
          closeTo(AppRadius.value, 0.1),
          reason: 'Radius must remain AppRadius.value at progress $raw',
        );
      }
    },
  );

  testWidgets(
    'preserves child State without remount across forward, settle, and reverse',
    (tester) async {
      final controller = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(milliseconds: 300),
      );
      addTearDown(controller.dispose);

      var initCount = 0;
      var disposeCount = 0;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PeekAnchorMorphTransition(
            animation: controller,
            secondaryAnimation: const AlwaysStoppedAnimation<double>(0),
            originRect: _card,
            destination: (_) => _slot,
            poster: const ColoredBox(
              key: Key('flyer'),
              color: Color(0xFF33CC66),
            ),
            child: _StatefulSentinelPage(
              onInit: () => initCount++,
              onDispose: () => disposeCount++,
            ),
          ),
        ),
      );
      await tester.pump();
      final stateBefore = tester.state(find.byType(_StatefulSentinelPage));

      controller.forward();
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pumpAndSettle();

      controller.reverse();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump(const Duration(milliseconds: 140));
      await tester.pumpAndSettle();

      expect(initCount, 1);
      expect(disposeCount, 0);
      expect(
        tester.state(find.byType(_StatefulSentinelPage)),
        same(stateBefore),
      );
    },
  );

  testWidgets(
    'drops ClipRRect clipper once settled so hit-testing is unrestricted',
    (tester) async {
      final controller = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(milliseconds: 300),
      );
      addTearDown(controller.dispose);
      var tapped = false;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(800, 600)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: PeekAnchorMorphTransition(
              animation: controller,
              secondaryAnimation: const AlwaysStoppedAnimation<double>(0),
              originRect: _card,
              destination: (_) => _slot,
              poster: const ColoredBox(
                key: Key('flyer'),
                color: Color(0xFF33CC66),
              ),
              child: Stack(
                children: [
                  const ColoredBox(
                    key: Key('page-bg'),
                    color: Color(0xFF0B0E16),
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    width: 48,
                    height: 48,
                    child: GestureDetector(
                      key: const Key('corner-target'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => tapped = true,
                      child: const ColoredBox(color: Colors.transparent),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      controller.value = 1.0;
      await tester.pump();

      final clipWidget = tester.widget<ClipRRect>(
        find
            .ancestor(
              of: find.byKey(const Key('page-bg')),
              matching: find.byType(ClipRRect),
            )
            .first,
      );
      expect(clipWidget.clipBehavior, Clip.none);
      expect(clipWidget.clipper, isNull);

      await tester.tapAt(const Offset(16, 16));
      await tester.pump();
      expect(tapped, isTrue);
    },
  );

  testWidgets(
    'routeTransitionActive tracks active flights and clears on settle or dispose',
    (tester) async {
      expect(PeekSharedFlight.routeTransitionActive.value, isFalse);

      final controller = await _pump(tester);
      expect(PeekSharedFlight.routeTransitionActive.value, isFalse);

      controller.forward();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(PeekSharedFlight.routeTransitionActive.value, isTrue);

      await tester.pumpAndSettle();
      expect(PeekSharedFlight.routeTransitionActive.value, isFalse);

      controller.reverse();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(PeekSharedFlight.routeTransitionActive.value, isTrue);

      // Unmounting mid-flight must still release the ref-count cleanly.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(PeekSharedFlight.routeTransitionActive.value, isFalse);
      controller.stop();
    },
  );

  testWidgets('contentMotion ref-count nests and never leaks a blur pause', (
    tester,
  ) async {
    addTearDown(PeekSharedFlight.resetContentMotionForTesting);

    expect(PeekSharedFlight.contentMotionActive.value, isFalse);
    expect(PeekSharedFlight.glassBlurPaused, isFalse);

    PeekSharedFlight.beginContentMotion();
    PeekSharedFlight.beginContentMotion();
    expect(PeekSharedFlight.contentMotionActive.value, isTrue);
    expect(PeekSharedFlight.glassBlurPaused, isTrue);

    PeekSharedFlight.endContentMotion();
    expect(
      PeekSharedFlight.contentMotionActive.value,
      isTrue,
      reason: 'the other page of the switch is still animating',
    );

    PeekSharedFlight.endContentMotion();
    expect(PeekSharedFlight.contentMotionActive.value, isFalse);
    expect(PeekSharedFlight.glassBlurPaused, isFalse);

    // A stray release must not drive the count negative.
    PeekSharedFlight.endContentMotion();
    PeekSharedFlight.beginContentMotion();
    expect(PeekSharedFlight.contentMotionActive.value, isTrue);
    PeekSharedFlight.endContentMotion();
    expect(PeekSharedFlight.contentMotionActive.value, isFalse);

    // A route flight pauses in-page glass through the same getter.
    PeekSharedFlight.beginRouteTransition();
    expect(PeekSharedFlight.glassBlurPaused, isTrue);
    PeekSharedFlight.endRouteTransition();
    expect(PeekSharedFlight.glassBlurPaused, isFalse);
  });

  testWidgets('transitionSource defaults to anchor-morph and is overridable', (
    tester,
  ) async {
    expect(
      PeekAnchorMorphTransition(
        animation: const AlwaysStoppedAnimation<double>(1.0),
        secondaryAnimation: kAlwaysDismissedAnimation,
        originRect: Rect.zero,
        destination: (size) => Offset.zero & size,
        child: const SizedBox.shrink(),
      ).transitionSource,
      'anchor-morph',
    );
    expect(
      PeekAnchorMorphTransition(
        animation: const AlwaysStoppedAnimation<double>(1.0),
        secondaryAnimation: kAlwaysDismissedAnimation,
        originRect: Rect.zero,
        destination: (size) => Offset.zero & size,
        transitionSource: 'warmup',
        child: const SizedBox.shrink(),
      ).transitionSource,
      'warmup',
    );
  });
}

Future<AnimationController> _pump(
  WidgetTester tester, {
  bool withPoster = true,
  Object? originCardToken,
  Rect originRect = _card,
}) async {
  final controller = AnimationController(
    vsync: const TestVSync(),
    duration: const Duration(milliseconds: 460),
  );
  addTearDown(controller.dispose);

  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: PeekAnchorMorphTransition(
        animation: controller,
        secondaryAnimation: const AlwaysStoppedAnimation<double>(0),
        originRect: originRect,
        originCardToken: originCardToken,
        destination: (_) => _slot,
        poster: withPoster
            ? const ColoredBox(key: Key('flyer'), color: Color(0xFF33CC66))
            : null,
        child: const _FakePage(),
      ),
    ),
  );
  await tester.pump();
  return controller;
}

RRect? _pageClipRect(WidgetTester tester) {
  final match = find.ancestor(
    of: find.byKey(const Key('page-bg')),
    matching: find.byType(ClipRRect),
  );
  if (match.evaluate().isEmpty) return null;
  final clipWidget = tester.widget<ClipRRect>(match.first);
  // A `Clip.none` layer paints no clip at all, which is how the settled state
  // stays free while keeping the same widget tree.
  if (clipWidget.clipBehavior == Clip.none) return null;
  final renderBox = tester.renderObject<RenderBox>(match.first);
  return clipWidget.clipper?.getClip(renderBox.size);
}

/// The artwork's rectangle in screen space, transforms included — i.e. what the
/// user actually sees, not where the widget was laid out.
Rect _paintedRect(WidgetTester tester) {
  final box = tester.renderObject<RenderBox>(find.byKey(const Key('flyer')));
  return MatrixUtils.transformRect(
    box.getTransformTo(null),
    Offset.zero & box.size,
  );
}

double? _pageOpacity(WidgetTester tester) {
  // The page is no longer faded by a fractional `Opacity` (that forced a
  // full-window saveLayer every frame). It is held at 0 or 1 and dimmed by the
  // `page-veil` rect, so the effective opacity is recovered from the veil.
  final match = find.ancestor(
    of: find.byKey(const Key('page-bg')),
    matching: find.byType(Opacity),
  );
  if (match.evaluate().isNotEmpty &&
      tester.widget<Opacity>(match.first).opacity <= 0.001) {
    return 0.0;
  }
  final veil = find.byKey(const Key('page-veil'));
  if (veil.evaluate().isEmpty) return 1.0;
  return 1.0 - tester.widget<ColoredBox>(veil).color.a;
}

double? _slotOpacity(WidgetTester tester) {
  final match = find.byKey(const Key('slot-opacity'));
  if (match.evaluate().isEmpty) return null;
  return tester.widget<Opacity>(match).opacity;
}

void _expectRect(Rect actual, Rect expected, {double tolerance = 0.6}) {
  expect(actual.left, closeTo(expected.left, tolerance));
  expect(actual.top, closeTo(expected.top, tolerance));
  expect(actual.width, closeTo(expected.width, tolerance));
  expect(actual.height, closeTo(expected.height, tolerance));
}

/// Only the two pieces of the contract the route relies on: the page reads the
/// flight flag, and it keeps the poster it is told not to paint.
class _FakePage extends StatelessWidget {
  const _FakePage();

  @override
  Widget build(BuildContext context) {
    final flying = PeekSharedFlight.flyingOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(key: Key('page-bg'), color: Color(0xFF0B0E16)),
        if (flying != null)
          ValueListenableBuilder<bool>(
            valueListenable: flying,
            builder: (context, flying, child) => Opacity(
              key: const Key('slot-opacity'),
              opacity: flying ? 0 : 1,
              child: child,
            ),
            child: const SizedBox(width: 360, height: 540),
          ),
      ],
    );
  }
}

class _StatefulSentinelPage extends StatefulWidget {
  const _StatefulSentinelPage({required this.onInit, required this.onDispose});

  final VoidCallback onInit;
  final VoidCallback onDispose;

  @override
  State<_StatefulSentinelPage> createState() => _StatefulSentinelPageState();
}

class _StatefulSentinelPageState extends State<_StatefulSentinelPage> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(color: Color(0xFF0B0E16));
  }
}
