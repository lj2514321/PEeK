import 'dart:async';
import 'dart:math' as math;

import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/app/peek_pipeline_exerciser.dart';
import 'package:embyplayer/src/app/startup_bootstrap.dart';
import 'package:embyplayer/src/core/domain/local_media_library.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/playback_settings.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/network/network_providers.dart';
import 'package:embyplayer/src/core/presentation/ambient_palette.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:embyplayer/src/core/utils/pinyin_matcher.dart';
import 'package:embyplayer/src/features/download/data/download_manager_service.dart';
import 'package:embyplayer/src/features/home/domain/home_feed.dart';
import 'package:embyplayer/src/features/scrobble/data/bangumi_store.dart';
import 'package:embyplayer/src/features/servers/data/media_library_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Startup loading gate that warms GPU/shader code paths and preloads session,
/// configuration, home feed data, and hero artwork before choreographing a
/// spatial glass curtain reveal into [child].
class PeekWarmupGate extends ConsumerStatefulWidget {
  const PeekWarmupGate({
    super.key,
    required this.child,
    this.bypassInTests = true,
    this.minSplashDuration = const Duration(milliseconds: 520),
    this.dataTimeout = const Duration(seconds: 8),
    this.artworkTimeout = const Duration(milliseconds: 1200),
  });

  final Widget child;
  final bool bypassInTests;
  final Duration minSplashDuration;
  final Duration dataTimeout;
  final Duration artworkTimeout;

  @override
  ConsumerState<PeekWarmupGate> createState() => _PeekWarmupGateState();
}

class _PeekWarmupGateState extends ConsumerState<PeekWarmupGate>
    with TickerProviderStateMixin {
  StartupLoadStage _stage = StartupLoadStage.graphicsPipeline;
  String? _accountLabel;
  bool _childMounted = false;
  bool _revealing = false;
  bool _dismantled = false;
  bool _disposed = false;
  final GlobalKey _childKey = GlobalKey();

  late final AnimationController _revealController;
  late final AnimationController _breathController;

  @override
  void initState() {
    super.initState();
    _revealController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
      value: 0.0,
    );
    _breathController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
      value: 0.0,
    );
    if (AppMotion.isTest && widget.bypassInTests) {
      _childMounted = true;
      _dismantled = true;
      _revealController.value = 1.0;
      return;
    }
    // Idle breathing glow runs only outside tests and only when animations
    // are allowed; it is stopped the moment the reveal choreography begins.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || AppMotion.isTest) return;
      if (MediaQuery.disableAnimationsOf(context)) return;
      _breathController.repeat();
    });
    unawaited(_runStartupWarmup());
  }

  @override
  void dispose() {
    _disposed = true;
    _breathController.dispose();
    _revealController.dispose();
    super.dispose();
  }

  Future<void> _runStartupWarmup() async {
    final minSplashFuture = widget.minSplashDuration > Duration.zero
        ? Future<void>.delayed(widget.minSplashDuration)
        : Future<void>.value();

    // 1. Warm up code-level lookup tables and offline caches alongside shader exerciser.
    PinyinMatcher.matches('PEeK', 'p');
    if (!AppMotion.isTest) {
      unawaited(AmbientPaletteExtractor.loadPersistedCache());
      unawaited(BangumiStore.prewarm());
      unawaited(
        DownloadManagerService.instance.init().catchError((Object error) {
          debugPrint('[startup] download manager prewarm skipped: $error');
        }),
      );
    }

    // 2. Restore session state, local libraries, and playback settings.
    if (mounted) {
      setState(() => _stage = StartupLoadStage.sessionAndConfig);
    }
    var accountState = const ServerAccountState();
    var localLibraries = const <LocalMediaLibrary>[];
    var playbackSettings = const PlaybackSettings();
    String? playbackSettingsError;

    await Future.wait([
      ref
          .read(serverAuthenticationProvider)
          .restoreSessionState()
          .then((value) => accountState = value)
          .catchError((Object error) {
            debugPrint('[startup] restoreSessionState failed: $error');
            return accountState;
          }),
      ref
          .read(localMediaLibraryProvider)
          .getLibraries()
          .then((value) => localLibraries = value)
          .catchError((Object error) {
            debugPrint('[startup] local libraries restore failed: $error');
            return localLibraries;
          }),
      ref
          .read(playbackSettingsStoreProvider)
          .read()
          .then((value) => playbackSettings = value)
          .catchError((Object error) {
            debugPrint('[startup] playback settings restore failed: $error');
            playbackSettingsError = '无法读取播放设置，已使用原画优先。';
            return playbackSettings;
          }),
    ]);
    if (!mounted) return;

    // 3. If an active session exists, preload home feed and library catalog data.
    HomeFeed? homeFeed;
    String? homeFeedError;
    var remoteLibraries = const <MediaItem>[];
    var sessionExpired = false;
    final activeAccount = accountState.activeSession;

    if (activeAccount != null) {
      ref
          .read(serverConnectivityProvider)
          .setTrackedServer(activeAccount.server.apiBaseUri);
      setState(() {
        _accountLabel =
            '${activeAccount.server.name} · ${activeAccount.userName}';
        _stage = StartupLoadStage.mediaData;
      });
      try {
        final feedFuture = ref.read(homeFeedProvider).load(activeAccount);
        final libsFuture = ref
            .read(mediaLibraryProvider)
            .getLibraries(activeAccount)
            .catchError((Object error) {
              if (error is MediaLibraryException &&
                  error.authenticationExpired) {
                sessionExpired = true;
              } else {
                debugPrint('[startup] library catalog preload failed: $error');
              }
              return const <MediaItem>[];
            });
        final fetched = await Future.wait<Object?>([
          feedFuture,
          libsFuture,
        ]).timeout(widget.dataTimeout);
        homeFeed = fetched[0] as HomeFeed?;
        remoteLibraries = (fetched[1] as List<MediaItem>?) ?? const [];
      } on MediaLibraryException catch (error) {
        if (error.authenticationExpired) {
          sessionExpired = true;
        } else {
          homeFeedError = error.message;
        }
      } on TimeoutException {
        debugPrint('[startup] media data preload timed out; continuing to UI.');
      } catch (error) {
        debugPrint('[startup] media data preload failed: $error');
      }
    }
    if (!mounted) return;

    // 4. Decode key hero backdrop and initial track artwork before reveal.
    if (homeFeed != null) {
      final heroTargets = homeFeed.heroItems.take(3).toList(growable: false);
      final trackTargets = homeFeed.continueWatching.items
          .take(4)
          .toList(growable: false);
      if (heroTargets.isNotEmpty || trackTargets.isNotEmpty) {
        setState(() => _stage = StartupLoadStage.artworkCache);
        await _precacheStartupArtwork(
          heroItems: heroTargets,
          trackItems: trackTargets,
        );
      }
    }
    if (!mounted) return;

    // 5. Commit preloaded data bundle and mount hydrated shell silently behind splash.
    ref
        .read(startupBootstrapProvider)
        .commit(
          StartupPreloadBundle(
            isReady: true,
            accountState: accountState,
            localLibraries: localLibraries,
            playbackSettings: playbackSettings,
            playbackSettingsError: playbackSettingsError,
            homeFeed: homeFeed,
            homeFeedError: homeFeedError,
            remoteLibraries: remoteLibraries,
            accountKey: activeAccount == null
                ? null
                : StartupPreloadBundle.accountKeyFor(activeAccount),
            sessionExpired: sessionExpired,
          ),
        );

    setState(() {
      _stage = StartupLoadStage.ready;
      _childMounted = true;
    });

    await minSplashFuture;
    if (!mounted) return;

    // Wait two frames while the opaque splash still covers the window so the
    // hydrated HomeShell settles layout and D3D11/Skia shader pipelines before
    // the spatial reveal transition begins (preventing frame drops during reveal).
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (!AppMotion.isTest) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }

    setState(() {
      _breathController.stop();
      _revealing = true;
    });

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    try {
      if (reduceMotion) {
        _revealController.value = 1.0;
      } else {
        await _revealController.forward();
      }
    } on TickerCanceled {
      return;
    }

    if (mounted) {
      setState(() => _dismantled = true);
      if (!AppMotion.isTest && !_disposed) {
        unawaited(
          _runIdlePrewarm(
            activeAccount: activeAccount,
            homeFeed: homeFeed,
            remoteLibraries: remoteLibraries,
          ),
        );
      }
    }
  }

  Future<void> _precacheStartupArtwork({
    required List<MediaItem> heroItems,
    required List<MediaItem> trackItems,
  }) async {
    final futures = <Future<void>>[];
    final seen = <String>{};

    for (final item in heroItems) {
      final uri = item.backdropUri ?? item.imageUri;
      if (uri == null || !seen.add('hero:${uri.toString()}')) continue;
      final provider = PeekMediaImage.provider(
        uri,
        headers: item.imageHeaders,
        kind: PeekMediaImageKind.backdrop,
      );
      futures.add(
        precacheImage(
          provider,
          context,
          onError: (_, _) {},
        ).catchError((Object _) {}),
      );
    }

    for (final item in trackItems) {
      final uri = item.backdropUri ?? item.imageUri;
      if (uri == null) continue;
      const trackWidth = 520;
      final budgetKey = '${PeekMediaImageCache.keyFor(uri)}@$trackWidth';
      if (!seen.add(budgetKey)) continue;
      final provider = PeekMediaImage.provider(
        uri,
        headers: item.imageHeaders,
        kind: item.kind == MediaItemKind.episode
            ? PeekMediaImageKind.episode
            : PeekMediaImageKind.backdrop,
        memCacheWidth: trackWidth,
      );
      futures.add(
        precacheImage(provider, context, onError: (_, _) {})
            .then((_) {
              PeekImageUploadBudget.markRevealed(budgetKey);
            })
            .catchError((Object _) {}),
      );
    }

    if (futures.isEmpty) return;
    try {
      await Future.wait(futures).timeout(widget.artworkTimeout);
    } catch (_) {
      // Non-fatal: partial or slow image decode should not block entry.
    }
  }

  Future<void> _runIdlePrewarm({
    required AuthenticatedServer? activeAccount,
    required HomeFeed? homeFeed,
    required List<MediaItem> remoteLibraries,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (_disposed || !mounted) return;

    final seen = <String>{};

    Future<bool> waitUntilIdle() async {
      while (PeekScrollMotion.isActive || PeekSharedFlight.glassBlurPaused) {
        if (_disposed || !mounted) return false;
        await Future<void>.delayed(const Duration(milliseconds: 180));
      }
      return !_disposed && mounted;
    }

    Future<void> warmItem(
      Uri? uri,
      Map<String, String> headers,
      PeekMediaImageKind kind,
      int memCacheWidth,
    ) async {
      if (uri == null || !await waitUntilIdle()) return;
      if (!mounted || _disposed) return;
      final budgetKey = '${PeekMediaImageCache.keyFor(uri)}@$memCacheWidth';
      if (!seen.add(budgetKey)) return;
      try {
        await precacheImage(
          PeekMediaImage.provider(
            uri,
            headers: headers,
            kind: kind,
            memCacheWidth: memCacheWidth,
          ),
          context,
          onError: (_, _) {},
        );
        PeekImageUploadBudget.markRevealed(budgetKey);
      } catch (_) {
        // Best-effort idle warmup never surfaces errors.
      }
      if (_disposed || !mounted) return;
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }

    if (homeFeed != null) {
      final latestMovieItems =
          homeFeed.latestMovies.groups.firstOrNull?.section.items.take(6) ??
          const <MediaItem>[];
      for (final item in latestMovieItems) {
        if (_disposed || !mounted) return;
        await warmItem(
          item.imageUri,
          item.imageHeaders,
          PeekMediaImageKind.poster,
          320,
        );
      }
      for (final item in homeFeed.latestEpisodes.items.take(4)) {
        if (_disposed || !mounted) return;
        await warmItem(
          item.backdropUri ?? item.imageUri,
          item.imageHeaders,
          PeekMediaImageKind.episode,
          520,
        );
      }
    }

    if (activeAccount != null && remoteLibraries.isNotEmpty) {
      if (!await waitUntilIdle()) return;
      try {
        final firstLib = remoteLibraries.first;
        final page1 = await ref
            .read(mediaLibraryProvider)
            .getItems(
              activeAccount,
              parentId: firstLib.id,
              collectionType: firstLib.collectionType,
              startIndex: 0,
              limit: 60,
              sort: MediaLibrarySort.nameAscending,
            );
        for (final item in page1.items.take(8)) {
          if (_disposed || !mounted) return;
          await warmItem(
            item.imageUri,
            item.imageHeaders,
            PeekMediaImageKind.poster,
            320,
          );
        }
      } catch (_) {
        // Ignore transient network errors during background warmup.
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if ((AppMotion.isTest && widget.bypassInTests) || _dismantled) {
      return KeyedSubtree(key: _childKey, child: widget.child);
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        // Underlying workspace with spatial pull-into-focus choreography during reveal.
        if (_childMounted)
          AnimatedBuilder(
            animation: _revealController,
            builder: (context, child) {
              final raw = _revealController.value;
              final focusT = const Interval(
                0.08,
                1.0,
                curve: PeekCurves.spatialEnter,
              ).transform(raw);
              final veilT = const Interval(
                0.08,
                0.85,
                curve: Curves.easeOutCubic,
              ).transform(raw);
              final scale = 0.965 + (0.035 * focusT);
              final veilAlpha = ((1.0 - veilT) * 0.24).clamp(0.0, 1.0);

              return Transform.scale(
                scale: scale,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    child!,
                    if (veilAlpha > 0.005)
                      IgnorePointer(
                        child: ColoredBox(
                          color: Colors.black.withValues(alpha: veilAlpha),
                        ),
                      ),
                  ],
                ),
              );
            },
            child: KeyedSubtree(key: _childKey, child: widget.child),
          ),

        // Live hardware shader pipeline exerciser rendered behind the opaque splash
        // before the reveal starts.
        if (!_revealing)
          const Positioned.fill(
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: RepaintBoundary(child: PeekPipelineExerciser()),
              ),
            ),
          ),

        // Choreographed VisionOS Startup Curtain & Spatial Iris Reveal
        Positioned.fill(
          child: IgnorePointer(
            ignoring: _revealing,
            child: AnimatedBuilder(
              animation: _revealController,
              builder: (context, _) {
                return _VisionWarmupSplashView(
                  stage: _stage,
                  accountLabel: _accountLabel,
                  revealProgress: _revealController.value,
                  breath: _breathController,
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _VisionWarmupSplashView extends StatelessWidget {
  const _VisionWarmupSplashView({
    required this.stage,
    required this.accountLabel,
    required this.revealProgress,
    required this.breath,
  });

  final StartupLoadStage stage;
  final String? accountLabel;
  final double revealProgress;

  /// Idle breathing driver (0->1 repeating sine) for the emblem glow.
  /// Frozen at its current phase once the reveal begins.
  final Animation<double> breath;

  @override
  Widget build(BuildContext context) {
    final steps = const ['图形管线', '会话配置', '片单缓存'];

    // Outgoing choreography intervals
    final contentT = const Interval(
      0.0,
      0.52,
      curve: Curves.easeOutCubic,
    ).transform(revealProgress);
    final veilT = const Interval(
      0.14,
      0.92,
      curve: PeekCurves.cinemaFade,
    ).transform(revealProgress);
    final haloPhase = const Interval(
      0.0,
      0.78,
      curve: Curves.easeOutCubic,
    ).transform(revealProgress);
    // Bell-shaped bloom peaking cleanly mid-curtain-lift.
    final haloOpacity = (haloPhase * (1.0 - haloPhase) * 4.0).clamp(0.0, 1.0);
    final backdropOpacity = (1.0 - veilT).clamp(0.0, 1.0);
    final contentOpacity = (1.0 - contentT).clamp(0.0, 1.0);

    return Stack(
      key: const ValueKey('startup-loading-page'),
      fit: StackFit.expand,
      children: [
        // Deep Cinema Backdrop Curtain (gently expands & dissolves)
        Opacity(
          opacity: backdropOpacity,
          child: Transform.scale(
            scale: 1.0 + (0.055 * veilT),
            child: ColoredBox(
              color: AppColors.vignette,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.0, -0.18),
                    radius: 0.95 + (0.25 * veilT),
                    colors: [
                      AppColors.cyan.withValues(alpha: 0.16),
                      // dart-define-allow-color: startup aperture deep violet bloom
                      const Color(0xFF581C87).withValues(alpha: 0.10),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        // Luminous Cinema Aperture Bloom sweeping outward during curtain lift
        if (haloOpacity > 0.01)
          IgnorePointer(
            child: Center(
              child: Transform.scale(
                scale: 0.72 + (1.05 * haloPhase),
                child: Opacity(
                  opacity: haloOpacity * 0.42,
                  child: Container(
                    width: 420,
                    height: 420,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.spotlightLight.withValues(alpha: 0.55),
                          AppColors.cyan.withValues(alpha: 0.25),
                          Colors.transparent,
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

        // Foreground Emblem, Stage Pills & Progress Telemetry (lifts & dissolves early)
        if (contentOpacity > 0.01)
          Opacity(
            opacity: contentOpacity,
            child: Transform.translate(
              offset: Offset(0, -24.0 * contentT),
              child: Transform.scale(
                scale: 1.0 + (0.075 * contentT),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Spatial Liquid Glass Emblem with idle breathing
                          // glow and Spotlight Gold brand glyph.
                          AnimatedBuilder(
                            animation: breath,
                            builder: (context, _) {
                              final breathT =
                                  0.5 -
                                  0.5 * math.cos(2 * math.pi * breath.value);
                              return Container(
                                width: 78,
                                height: 78,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Colors.white.withValues(alpha: 0.16),
                                      Colors.white.withValues(alpha: 0.05),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(22),
                                  border: Border.all(
                                    color: AppColors.spotlightLight.withValues(
                                      alpha: 0.34 + 0.24 * breathT,
                                    ),
                                    width: 1.2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.cyan.withValues(
                                        alpha: 0.28 * (0.55 + 0.45 * breathT),
                                      ),
                                      blurRadius: 38,
                                      spreadRadius: 2,
                                    ),
                                    BoxShadow(
                                      color: AppColors.spotlight.withValues(
                                        alpha: 0.14 + 0.12 * breathT,
                                      ),
                                      blurRadius: 26,
                                      offset: const Offset(0, -4),
                                    ),
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.55,
                                      ),
                                      blurRadius: 30,
                                      offset: const Offset(0, 14),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: ShaderMask(
                                    shaderCallback: (bounds) =>
                                        const LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            AppColors.spotlightLight,
                                            AppColors.spotlight,
                                          ],
                                        ).createShader(bounds),
                                    child: const Icon(
                                      Icons.play_arrow_rounded,
                                      size: 42,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 22),

                          // Title typography
                          const Text(
                            'PEeK',
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 2.5,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Subtitle badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: AppRadius.borderCapsule,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                                width: 1.0,
                              ),
                            ),
                            child: const Text(
                              'SPATIAL MOTION ENGINE · 2026',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.4,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ),
                          if (accountLabel != null) ...[
                            const SizedBox(height: 14),
                            Container(
                              key: const ValueKey('startup-account-badge'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.spotlight.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: AppRadius.borderCapsule,
                                border: Border.all(
                                  color: AppColors.spotlight.withValues(
                                    alpha: 0.36,
                                  ),
                                  width: 1.0,
                                ),
                              ),
                              child: Text(
                                accountLabel!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.spotlightLight,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 24),

                          // Step pills
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              for (var i = 0; i < steps.length; i++)
                                _StartupStepChip(
                                  label: steps[i],
                                  completed: stage.stepIndex > i,
                                  active: stage.stepIndex == i,
                                ),
                            ],
                          ),
                          const SizedBox(height: 20),

                          // Smooth determinate progress bar
                          TweenAnimationBuilder<double>(
                            tween: Tween<double>(end: stage.progress),
                            duration: AppMotion.responsive(
                              context,
                              const Duration(milliseconds: 280),
                            ),
                            curve: Curves.easeOutCubic,
                            builder: (context, animatedValue, _) {
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(2),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.spotlight.withValues(
                                            alpha: 0.30,
                                          ),
                                          blurRadius: 10,
                                          spreadRadius: -1,
                                        ),
                                      ],
                                    ),
                                    child: SizedBox(
                                      width: 220,
                                      height: 4,
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(2),
                                        child: LinearProgressIndicator(
                                          key: const ValueKey(
                                            'startup-progress-bar',
                                          ),
                                          value: animatedValue,
                                          backgroundColor: Colors.white10,
                                          valueColor:
                                              const AlwaysStoppedAnimation<
                                                Color
                                              >(AppColors.spotlightLight),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    '${stage.label} (${(animatedValue * 100).round()}%)',
                                    key: const ValueKey('startup-stage-label'),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w400,
                                      color: AppColors.textSecondary,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _StartupStepChip extends StatelessWidget {
  const _StartupStepChip({
    required this.label,
    required this.completed,
    required this.active,
  });

  final String label;
  final bool completed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final Color borderColor;
    final Color backgroundColor;
    final Color textColor;
    final IconData icon;

    if (completed) {
      borderColor = AppColors.success.withValues(alpha: 0.42);
      backgroundColor = AppColors.success.withValues(alpha: 0.14);
      textColor = Colors.white;
      icon = Icons.check_circle_rounded;
    } else if (active) {
      borderColor = AppColors.cyan.withValues(alpha: 0.48);
      backgroundColor = AppColors.cyan.withValues(alpha: 0.14);
      textColor = Colors.white;
      icon = Icons.bolt_rounded;
    } else {
      borderColor = Colors.white.withValues(alpha: 0.12);
      backgroundColor = Colors.white.withValues(alpha: 0.04);
      textColor = AppColors.textTertiary;
      icon = Icons.radio_button_unchecked_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: AppRadius.borderCapsule,
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: textColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: active || completed
                  ? FontWeight.w600
                  : FontWeight.w500,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}
