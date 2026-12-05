import 'dart:async';

import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/app/app_routes.dart';
import 'package:embyplayer/src/app/startup_bootstrap.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/presentation/app_chrome.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:embyplayer/src/core/presentation/peek_tab_interfaces.dart';
import 'package:embyplayer/src/features/home/domain/home_feed.dart';
import 'package:embyplayer/src/features/home/presentation/home_hero_carousel.dart';
import 'package:embyplayer/src/features/home/presentation/home_media_tracks.dart';
import 'package:embyplayer/src/features/player/data/external_player_service.dart';
import 'package:embyplayer/src/features/player/data/playback_service.dart';
import 'package:embyplayer/src/features/player/presentation/global_playback_coordinator.dart';
import 'package:embyplayer/src/features/servers/data/media_library_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AuthenticatedHomePage extends ConsumerStatefulWidget {
  const AuthenticatedHomePage({
    super.key,
    required this.account,
    required this.onOpenLibrary,
    required this.onSessionExpired,
    this.active = true,
    this.clock,
  });

  final AuthenticatedServer account;
  final VoidCallback onOpenLibrary;
  final Future<void> Function() onSessionExpired;
  final bool active;
  final DateTime Function()? clock;

  @override
  ConsumerState<AuthenticatedHomePage> createState() =>
      AuthenticatedHomePageState();
}

class AuthenticatedHomePageState extends ConsumerState<AuthenticatedHomePage>
    implements PeekScrollableTab, PeekRefreshableTab {
  final _scrollController = SmoothScrollController();
  HomeFeed? _feed;
  bool _loading = true;
  bool _refreshing = false;
  String? _pageError;
  String? _planningItemId;
  Timer? _dailyRecommendationTimer;
  bool _refreshingRecommendations = false;
  int _activeHeroIndex = 0;
  MediaItem? _hoveredAmbientItem;
  Timer? _ambientHoverDebounce;

  @override
  void initState() {
    super.initState();
    final preloaded = ref
        .read(startupBootstrapProvider)
        .consumeHomeFeedFor(widget.account);
    if (preloaded != null) {
      _feed = preloaded.feed;
      _pageError = preloaded.error;
      _loading = false;
      if (preloaded.feed != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _feed != null) _precacheFeedItems(_feed!);
        });
      }
    } else {
      Future<void>.microtask(_load);
    }
    _scheduleDailyRecommendationRefresh();
  }

  @override
  void didUpdateWidget(covariant AuthenticatedHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.account.userId != widget.account.userId ||
        oldWidget.account.server.serverId != widget.account.server.serverId) {
      _feed = null;
      _activeHeroIndex = 0;
      _hoveredAmbientItem = null;
      Future<void>.microtask(_load);
      _scheduleDailyRecommendationRefresh();
    }
  }

  @override
  void dispose() {
    _ambientHoverDebounce?.cancel();
    _dailyRecommendationTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void refreshOnReconnect() {
    if (!mounted) return;
    if (_pageError != null || _feed == null) {
      unawaited(_load(forceRefresh: true));
    }
  }

  @override
  void scrollToTop() {
    if (!_scrollController.hasClients) return;
    final duration = AppMotion.responsive(context, AppMotion.standard);
    if (duration == Duration.zero) {
      _scrollController.jumpTo(0);
      return;
    }
    _scrollController.animateTo(
      0,
      duration: duration,
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _loading = _feed == null;
      _pageError = null;
    });
    try {
      final feed = await ref
          .read(homeFeedProvider)
          .load(widget.account, forceRefresh: forceRefresh);
      if (mounted) {
        setState(() {
          _feed = feed;
          _activeHeroIndex = 0;
        });

        // Pre-cache hero backdrops & posters plus initial track items so first click is instant
        if (mounted) {
          _precacheFeedItems(feed);
        }
      }
    } on MediaLibraryException catch (error) {
      if (error.authenticationExpired) {
        await widget.onSessionExpired();
      } else if (mounted) {
        setState(() => _pageError = error.message);
      }
    } on Object {
      if (mounted) {
        setState(() => _pageError = '首页内容暂时无法读取，请检查服务器连接。');
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  Future<void> _refreshContinueWatching({
    bool force = false,
    bool silent = false,
  }) async {
    final currentFeed = _feed;
    if (currentFeed == null) {
      await _load();
      return;
    }
    if (_refreshing && !force) return;
    if (!silent) {
      setState(() => _refreshing = true);
    }
    try {
      final feed = await ref
          .read(homeFeedProvider)
          .refreshContinueWatching(widget.account, currentFeed);
      if (mounted) setState(() => _feed = feed);
    } on MediaLibraryException catch (error) {
      if (error.authenticationExpired) {
        await widget.onSessionExpired();
      }
    } finally {
      if (mounted && !silent) {
        setState(() => _refreshing = false);
      }
    }
  }

  static const _recommendationRefreshInterval = Duration(hours: 24);

  void _scheduleDailyRecommendationRefresh() {
    _dailyRecommendationTimer?.cancel();
    _dailyRecommendationTimer = Timer(
      _recommendationRefreshInterval,
      () => unawaited(_runDailyRecommendationRefresh()),
    );
  }

  Future<void> _runDailyRecommendationRefresh() async {
    await _refreshDailyRecommendations();
    if (mounted) _scheduleDailyRecommendationRefresh();
  }

  Future<void> _refreshDailyRecommendations() async {
    final currentFeed = _feed;
    if (currentFeed == null || _refreshing || _refreshingRecommendations) {
      return;
    }
    _refreshingRecommendations = true;
    try {
      final feed = await ref
          .read(homeFeedProvider)
          .refreshRecommendations(widget.account, currentFeed);
      if (mounted) {
        setState(() {
          _feed = feed;
          _activeHeroIndex = 0;
        });
      }
    } on MediaLibraryException catch (error) {
      if (error.authenticationExpired) {
        await widget.onSessionExpired();
      }
    } finally {
      _refreshingRecommendations = false;
    }
  }

  void _precacheFeedItems(HomeFeed feed) {
    for (final hero in feed.heroItems) {
      _precacheItemForDetail(hero);
    }
    for (final item in feed.continueWatching.items.take(6)) {
      _precacheItemForDetail(item);
    }
    for (final group in feed.latestMovies.groups) {
      for (final item in group.section.items.take(6)) {
        _precacheItemForDetail(item);
      }
    }
    for (final item in feed.latestEpisodes.items.take(6)) {
      _precacheItemForDetail(item);
    }
  }

  List<Future<void>> _precacheItemForDetail(MediaItem item) {
    if (!mounted) return const [];
    final futures = <Future<void>>[];
    if (item.imageUri != null) {
      futures.add(
        PeekMediaImage.precache(
          context,
          item.imageUri!,
          headers: item.imageHeaders,
          kind: PeekMediaImageKind.poster,
        ),
      );
    }
    return futures;
  }

  Future<void> _openDetails(MediaItem item, {bool heroVignette = false}) async {
    _ambientHoverDebounce?.cancel();
    _precacheItemForDetail(item);

    await AppRoutes.openMediaDetail(
      context,
      heroVignette: heroVignette,
      account: widget.account,
      item: item,
    );
    if (!mounted) return;

    // Allow reverse pop transition to finish cleanly before updating continue watching.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;

    await _refreshContinueWatching(silent: true);
  }

  Future<void> _continuePlayback(MediaItem item) async {
    if (_planningItemId != null) return;
    setState(() => _planningItemId = item.id);
    try {
      final coordinator = ref.read(globalPlaybackCoordinatorProvider.notifier);
      final livePos = coordinator.getEffectivePosition(item.id);
      final effectiveItem = livePos != null && livePos > item.resumePosition
          ? item.copyWith(resumePosition: livePos)
          : item;
      final prepared = await ref
          .read(playbackPreparationProvider)
          .prepare(widget.account, effectiveItem, startPosition: livePos);
      if (!mounted) return;

      if (prepared.settings.useExternalPlayer) {
        final service = ref.read(externalPlayerServiceProvider);
        final launched = await service.launch(
          prepared.plan,
          executablePath: prepared.settings.externalPlayerPath,
          title: item.name,
        );
        if (!mounted) return;
        if (launched) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('已在外部播放器中启动《${item.name}》')));
          await _refreshContinueWatching(silent: true);
          return;
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('未能唤起外部播放器，正在回退到内置播放器...')),
          );
        }
      }

      await AppRoutes.openPlayback(
        context,
        account: widget.account,
        item: prepared.item,
        plan: prepared.plan,
        queue: prepared.queue,
        hardwareDecodingMode: prepared.settings.hardwareDecodingMode,
        maxStreamingBitrate: prepared.settings.maxStreamingBitrate,
        subtitlePreferences: prepared.settings.subtitlePreferences,
        enableMiniPlayer: prepared.settings.enableMiniPlayer,
        longPressSpeed: prepared.settings.longPressSpeed,
      );
      if (mounted) await _refreshContinueWatching(silent: true);
    } on PlaybackServiceException catch (error) {
      if (mounted) _showPlaybackError(error.message);
    } on Object catch (error) {
      if (mounted) _showPlaybackError('$error');
    } finally {
      if (mounted) setState(() => _planningItemId = null);
    }
  }

  void _showPlaybackError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('无法开始播放：$message')));
  }

  MediaItem? _resolveAmbientItem(HomeFeed? feed) {
    if (_hoveredAmbientItem != null) return _hoveredAmbientItem;
    if (feed == null || feed.heroItems.isEmpty) return null;
    final safeIndex = _activeHeroIndex.clamp(0, feed.heroItems.length - 1);
    return feed.heroItems[safeIndex];
  }

  void _syncGlobalAmbient(MediaItem? item, int paletteSeed) {
    final uri = item?.backdropUri ?? item?.imageUri;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SpatialAmbientController.instance.update(
        itemId: item?.id,
        imageUri: uri,
        imageHeaders: item?.imageHeaders ?? const {},
        paletteSeed: paletteSeed,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(globalPlaybackCoordinatorProvider, (prev, next) {
      final wasActive =
          prev?.mode == PlaybackPresentationMode.mini ||
          prev?.mode == PlaybackPresentationMode.window ||
          prev?.mode == PlaybackPresentationMode.full;
      if (wasActive && next.mode == PlaybackPresentationMode.hidden) {
        unawaited(_refreshContinueWatching(silent: true));
        Future.delayed(const Duration(milliseconds: 800), () {
          if (mounted) {
            unawaited(_refreshContinueWatching(force: true, silent: true));
          }
        });
      }
    });
    final feed = _feed;
    final ambientItem = _resolveAmbientItem(feed);
    _syncGlobalAmbient(ambientItem, _activeHeroIndex);
    final hasGlobalBackdrop = AmbientBackdropScope.hasAncestor(context);
    final topInset = ShellChromeInsets.topOf(context);

    return Stack(
      fit: StackFit.expand,
      children: [
        // Fallback local backdrop only when pumped standalone outside HomeShell
        if (!hasGlobalBackdrop)
          Positioned.fill(
            child: IgnorePointer(
              child: VisionSpatialAmbientBackdrop(
                item: ambientItem,
                paletteSeed: _activeHeroIndex,
              ),
            ),
          ),
        // Layer 1: Spatial Liquid Glass Scroll Content
        RefreshIndicator(
          edgeOffset: topInset,
          onRefresh: () => _load(forceRefresh: true),
          child: Builder(
            builder: (context) {
              final compact = MediaQuery.sizeOf(context).width < 720;
              final leftPadding = compact ? 0.0 : 28.0;
              const scrollbarWidth = 16.0;
              final rightPadding = compact ? 0.0 : scrollbarWidth;
              return PeekSmoothScroll(
                controller: _scrollController,
                child: CustomScrollView(
                  key: const PageStorageKey('authenticated-home-scroll-view'),
                  controller: _scrollController,
                  scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        leftPadding,
                        (compact ? 8 : 12) + topInset,
                        rightPadding,
                        10,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: HomeHeading(
                          account: widget.account,
                          refreshing: _refreshing,
                          onRefresh: () => unawaited(_load(forceRefresh: true)),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        leftPadding,
                        0,
                        rightPadding,
                        0,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _loading && feed == null
                            ? const HomeHeroSkeleton()
                            : feed?.heroItems.isNotEmpty ?? false
                            ? HomeHeroCarousel(
                                items: feed!.heroItems,
                                continueWatchingItems:
                                    feed.continueWatching.items,
                                dailyRecommendations:
                                    feed.dailyRecommendations.items.isNotEmpty,
                                active: widget.active,
                                planningItemId: _planningItemId,
                                onActiveIndexChanged: (index) {
                                  if (_activeHeroIndex != index) {
                                    _activeHeroIndex = index;
                                    _hoveredAmbientItem = null;
                                    final currentFeed = _feed;
                                    if (currentFeed != null &&
                                        currentFeed.heroItems.isNotEmpty) {
                                      final safeIndex = index.clamp(
                                        0,
                                        currentFeed.heroItems.length - 1,
                                      );
                                      _syncGlobalAmbient(
                                        currentFeed.heroItems[safeIndex],
                                        index,
                                      );
                                    }
                                  }
                                },
                                onPlay: (item) =>
                                    unawaited(_continuePlayback(item)),
                                onDetails: (item) => unawaited(
                                  _openDetails(item, heroVignette: true),
                                ),
                              )
                            : HomeEmptyHero(
                                error: _pageError,
                                onOpenLibrary: widget.onOpenLibrary,
                                onRetry: () =>
                                    unawaited(_load(forceRefresh: true)),
                              ),
                      ),
                    ),
                    if (_pageError != null && feed?.heroItem != null)
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          leftPadding,
                          14,
                          rightPadding,
                          0,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: HomeSectionNotice(
                            message: _pageError!,
                            onRetry: () => unawaited(_load(forceRefresh: true)),
                          ),
                        ),
                      ),
                    if (_loading && feed == null)
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          leftPadding,
                          24,
                          rightPadding,
                          0,
                        ),
                        sliver: const SliverToBoxAdapter(
                          child: HomeTracksSkeleton(),
                        ),
                      )
                    else if (feed != null)
                      ..._feedSlivers(
                        feed,
                        leftPadding: leftPadding,
                        rightPadding: rightPadding,
                        compact: compact,
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  List<Widget> _feedSlivers(
    HomeFeed feed, {
    required double leftPadding,
    required double rightPadding,
    required bool compact,
  }) {
    return [
      if (feed.continueWatching.items.isNotEmpty ||
          feed.continueWatching.hasError)
        _sectionSliver(
          title: '继续观看',
          eyebrow: 'PICK UP WHERE YOU LEFT OFF',
          section: feed.continueWatching,
          portrait: false,
          leftPadding: leftPadding,
          rightPadding: rightPadding,
          compact: compact,
        ),
      for (final group in feed.latestMovies.groups)
        if (!group.section.isEmpty || group.section.hasError)
          _sectionSliver(
            title: '${group.library.name} · 最近添加',
            eyebrow: 'RECENTLY ADDED MOVIES',
            section: group.section,
            portrait: true,
            leftPadding: leftPadding,
            rightPadding: rightPadding,
            compact: compact,
            railId: 'latest-movies-${group.library.id}',
            libraryActionLabel: '全部媒体库',
          ),
      if (feed.latestMovies.groups.isEmpty && feed.latestMovies.error != null)
        _sectionSliver(
          title: '最近添加的电影',
          eyebrow: 'NEW IN YOUR LIBRARY',
          section: HomeFeedSection(error: feed.latestMovies.error),
          portrait: true,
          leftPadding: leftPadding,
          rightPadding: rightPadding,
          compact: compact,
        ),
      if (!feed.latestEpisodes.isEmpty || feed.latestEpisodes.hasError)
        _sectionSliver(
          title: '最新剧集',
          eyebrow: 'FRESH EPISODES',
          section: feed.latestEpisodes,
          portrait: false,
          leftPadding: leftPadding,
          rightPadding: rightPadding,
          compact: compact,
        ),
    ];
  }

  Widget _sectionSliver({
    required String title,
    required String eyebrow,
    required HomeFeedSection section,
    required bool portrait,
    required double leftPadding,
    required double rightPadding,
    required bool compact,
    String? railId,
    String libraryActionLabel = '查看媒体库',
  }) {
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(
        leftPadding,
        compact ? 20 : 26,
        rightPadding,
        0,
      ),
      sliver: SliverToBoxAdapter(
        child: section.items.isEmpty
            ? HomeSectionNotice(
                title: title,
                message: section.error ?? '这里暂时没有内容。',
                onRetry: () => unawaited(_load(forceRefresh: true)),
              )
            : HomeMediaTrack(
                title: title,
                eyebrow: eyebrow,
                items: section.items,
                portrait: portrait,
                compact: compact,
                railId: railId ?? title,
                libraryActionLabel: libraryActionLabel,
                onOpen: (item) => unawaited(_openDetails(item)),
                onHover: (item) {
                  if (_scrollController.hasClients &&
                      _scrollController.position.isScrollingNotifier.value) {
                    return;
                  }
                  if (_hoveredAmbientItem?.id != item.id) {
                    _hoveredAmbientItem = item;
                    _precacheItemForDetail(item);
                    _ambientHoverDebounce?.cancel();
                    _ambientHoverDebounce = Timer(
                      const Duration(milliseconds: 260),
                      () {
                        if (!mounted || _hoveredAmbientItem?.id != item.id) {
                          return;
                        }
                        if (_scrollController.hasClients &&
                            _scrollController
                                .position
                                .isScrollingNotifier
                                .value) {
                          return;
                        }
                        _syncGlobalAmbient(item, 0);
                      },
                    );
                  }
                },
                onOpenLibrary: widget.onOpenLibrary,
              ),
      ),
    );
  }
}
