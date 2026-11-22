import 'dart:async';

import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/presentation/peek_media_poster_card.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/features/details/presentation/detail_hero_layout.dart';
import 'package:flutter/material.dart';

/// Renders the detail page for an item once, offscreen, as soon as the pointer
/// shows intent — so the first real navigation does not pay the one-time
/// pipeline compilation and image decode.
///
/// Why this is cheap: most of the cost is process-global. The startup
/// exerciser (`PeekPipelineExerciser`) already compiles the shared page and
/// transition pipelines, which measured 502 ms of first-push raster down to
/// ~155 ms; the residual per-item work is what this covers (a real page
/// rendered once brings the next push to ~20 ms).
///
/// Why it is invisible: the render is an overlay entry whose opaque cover is
/// painted immediately on top of the page, and the whole entry is wrapped in
/// [IgnorePointer], so it can neither be seen nor clicked. Painting still
/// happens — that is the entire point — because Flutter paints both layers of
/// the stack.
abstract final class PeekDetailPrewarm {
  /// Items already rendered, most recent last. Bounded: this is a warm-up
  /// cache, not a feature cache.
  static final List<String> _warmed = <String>[];

  /// Only one offscreen render at a time: each costs a frame of GPU work.
  static String? _inFlight;
  static Timer? _dwell;
  static OverlayEntry? _activeEntry;

  /// --dart-define=PEEK_PREWARM=true restores the hover pre-warm, so the
  /// trade above can be re-measured instead of remembered.
  static const bool _enabled = bool.fromEnvironment('PEEK_PREWARM');

  static const int _maxRemembered = 96;

  /// How long the pointer must rest on a card before a render is worth it.
  ///
  /// The card's hover animation lasts ~220 ms and the warm-up costs one heavy
  /// raster frame (~36 ms once the startup exerciser has run, ~337 ms on a
  /// cold process). Landing that frame inside the hover animation is visible
  /// as a stutter, so the dwell deliberately outlasts it: pausing on a card
  /// for 400 ms is the signal that the user is reading it rather than passing
  /// through. An idle gate was tried first and does not work —
  /// `transientCallbackCount` is already 0 inside a post-frame callback.
  static const Duration _dwellDuration = Duration(milliseconds: 400);

  static bool _hooksRegistered = false;

  /// Binds app-level detail prewarm hooks to core presentation primitives.
  static void ensureHooksRegistered() {
    if (_hooksRegistered) return;
    _hooksRegistered = true;
    PeekMotionOrigin.onInteractionStart = cancelAll;
    PeekMediaPosterCard.onSchedulePrewarm = (context, item) {
      schedule(context, item: item);
    };
  }

  static bool get isWarming => _inFlight != null;

  /// Immediately cancels any pending dwell timer and unmounts any in-flight
  /// prewarm stage, ensuring background prewarm never steals GPU frames from an
  /// active foreground user interaction or route transition.
  static void cancelAll() {
    _dwell?.cancel();
    _dwell = null;
    if (_activeEntry != null) {
      if (_activeEntry!.mounted) {
        try {
          _activeEntry!.remove();
        } catch (_) {}
      }
      _activeEntry = null;
    }
    _inFlight = null;
  }

  /// Call from a `MouseRegion.onEnter` on anything that opens a detail page.
  static void schedule(BuildContext context, {required MediaItem item}) {
    // Off by default. Measured on Windows (ANGLE/D3D11, 1280x800, profile): the
    // first prewarm paints a whole detail page — blurred ambient bloom included
    // — inside a single hover frame, which cost 227 ms of raster and 23 ms of
    // build on this machine, and the startup exerciser does not cover it. What
    // it buys is 8 ms on the first real flight (49 vs 57 ms) and one fewer frame
    // over 33 ms. That trade is not worth a fifth-of-a-second freeze the pointer
    // cannot escape, so the code stays behind a define for A/B work only.
    if (!_enabled) return;
    // Never in widget tests: this inserts overlay entries and burns frames.
    if (AppMotion.isTest) return;
    if (item.kind == MediaItemKind.person) return;
    if (_warmed.contains(item.id) || _inFlight == item.id) return;

    final modalRoute = ModalRoute.of(context);
    if (modalRoute?.animation?.isAnimating == true) return;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    _inFlight = item.id;
    // Resting on another card first cancels this one: the guard below sees a
    // different in-flight id.
    _dwell?.cancel();
    _dwell = Timer(_dwellDuration, () {
      if (_inFlight != item.id) return;
      _render(overlay, item);
    });
  }

  static void _render(OverlayState overlay, MediaItem item) {
    var removed = false;
    var settleHandled = false;
    late final OverlayEntry entry;

    void remove() {
      if (removed) return;
      removed = true;
      if (_activeEntry == entry) _activeEntry = null;
      if (entry.mounted) {
        try {
          entry.remove();
        } catch (_) {
          // The overlay may already be gone during teardown.
        }
      }
      _remember(item.id);
      if (_inFlight == item.id) _inFlight = null;
    }

    // The transition drops its anti-aliased rounded clip when it completes
    // (`ClipRRect` -> `Clip.none`), which re-rasterizes the whole page without
    // the clip mask. Measured: that single frame was 142 ms of the first
    // entry, so the warm-up must paint the settled state too, not just the
    // animated one.
    void onSettled() {
      if (settleHandled) return;
      settleHandled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        WidgetsBinding.instance.addPostFrameCallback((_) => remove());
      });
    }

    entry = OverlayEntry(
      builder: (_) => Positioned.fill(
        child: IgnorePointer(
          // 1% opacity: imperceptible over the running UI, but still painted,
          // so the pipelines still compile.
          //
          // Do NOT put an opaque cover on top of this entry: the overlay is
          // the topmost layer of the app, so a cover would blank the whole
          // window for the duration of every warm-up. (A first revision did
          // exactly that and produced a full-window flash on each new hover.)
          child: Opacity(
            opacity: 0.01,
            // Runs the real transition wrapper: the scaled, anti-aliased
            // rounded-clip composite compiles a different pipeline than a
            // settled page, and it was worth ~174 ms of the first-entry spike.
            child: _PrewarmStage(item: item, onSettled: onSettled),
          ),
        ),
      ),
    );

    _activeEntry = entry;
    overlay.insert(entry);

    // Safety net: if the transition never settles (window hidden, app closing),
    // release the slot so a later hover can try again.
    Timer(const Duration(seconds: 3), remove);
  }

  static void _remember(String id) {
    _warmed.remove(id);
    _warmed.add(id);
    while (_warmed.length > _maxRemembered) {
      _warmed.removeAt(0);
    }
  }
}

/// The offscreen payload: the item's poster, drawn once at the size the flight
/// will draw it.
///
/// Two measurements got us here. A full-page prewarm cost 227 ms in one hover
/// frame and bought 8 ms on the first flight. Then the first-open spike was
/// isolated: with the fixtures' artwork removed, a 42.9 ms frame disappears
/// entirely and only the page's own 22 ms first paint is left. So the expensive
/// thing is one image drawn at the flight's size, and that — nothing larger — is
/// what this stage pays for.
class _PrewarmStage extends StatefulWidget {
  const _PrewarmStage({required this.item, this.onSettled});

  final MediaItem item;

  /// Fired after the poster has been painted, so the stage can be torn down.
  final VoidCallback? onSettled;

  @override
  State<_PrewarmStage> createState() => _PrewarmStageState();
}

class _PrewarmStageState extends State<_PrewarmStage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // A second frame so the artwork decode, if it was still running, lands
      // before the stage is torn down.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onSettled?.call();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final width = DetailHeroLayout.of(MediaQuery.sizeOf(context)).posterWidth;
    return Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: width,
        height: width / DetailHeroLayout.posterAspectRatio,
        child: DetailPosterArt(item: widget.item, decorated: false),
      ),
    );
  }
}

/// Wraps any card that opens a detail page and schedules a background render
/// the first time the pointer rests on it.
class PeekDetailPrewarmOnHover extends StatelessWidget {
  const PeekDetailPrewarmOnHover({
    super.key,
    required this.item,
    required this.child,
  });

  final MediaItem item;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => PeekDetailPrewarm.schedule(context, item: item),
      child: child,
    );
  }
}
