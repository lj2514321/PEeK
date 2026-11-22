import 'dart:async';

import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/app/app_routes.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/media_library_exception.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:embyplayer/src/features/details/presentation/detail_hero_section.dart';
import 'package:embyplayer/src/features/details/presentation/detail_sections.dart';
import 'package:embyplayer/src/features/details/presentation/identify_dialog.dart';
import 'package:embyplayer/src/features/download/presentation/batch_download_sheet.dart';
import 'package:embyplayer/src/features/player/data/external_player_service.dart';
import 'package:embyplayer/src/features/player/data/playback_service.dart';
import 'package:embyplayer/src/features/player/presentation/global_playback_coordinator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MediaDetailPage extends ConsumerStatefulWidget {
  const MediaDetailPage({
    super.key,
    required this.account,
    required this.initialItem,
    this.isWarmup = false,
  });

  final AuthenticatedServer? account;
  final MediaItem initialItem;
  final bool isWarmup;

  @override
  ConsumerState<MediaDetailPage> createState() => _MediaDetailPageState();
}

class _MediaDetailPageState extends ConsumerState<MediaDetailPage> {
  late MediaItem _item = widget.initialItem;
  List<MediaItem> _similarItems = const [];
  List<MediaItem> _episodes = const [];
  List<MediaItem> _collections = const [];
  List<MediaItem> _collectionItems = const [];
  final GlobalKey _collectionSectionKey = GlobalKey();
  int _selectedSeasonNumber = 1;
  bool _loadingDetails = false;
  bool _planningPlayback = false;
  String? _planningEpisodeId;
  bool _updatingFavorite = false;
  bool _updatingPlayed = false;
  String? _detailError;
  String? _similarError;
  String? _playbackError;
  String? _selectedMediaSourceId;
  final _scrollController = SmoothScrollController();
  final ValueNotifier<bool> _showScrolledTitleNotifier = ValueNotifier<bool>(
    false,
  );
  ValueNotifier<double>? _flightScrollOffset;
  bool _hydrated = false;
  Animation<double>? _routeAnimation;
  AnimationStatusListener? _routeStatusListener;
  Timer? _hydrationFallbackTimer;

  @override
  void initState() {
    super.initState();
    if (widget.initialItem.mediaSources.isNotEmpty) {
      _selectedMediaSourceId = widget.initialItem.mediaSources.first.id;
    }
    _selectedSeasonNumber = widget.initialItem.parentIndexNumber ?? 1;
    _scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _flightScrollOffset = PeekSharedFlight.scrollOffsetOf(context);
    _subscribeRouteAnimation();
  }

  void _subscribeRouteAnimation() {
    if (widget.isWarmup ||
        _hydrated ||
        (widget.initialItem.kind == MediaItemKind.person &&
            widget.account != null)) {
      return;
    }

    if (AppMotion.isTest) {
      _scheduleHydration();
      return;
    }

    final modalRoute = ModalRoute.of(context);
    final animation = modalRoute?.animation;
    if (animation == null || animation.isCompleted) {
      _scheduleHydration();
      return;
    }

    if (_routeAnimation == null) {
      _routeAnimation = animation;
      _routeStatusListener = (status) {
        if (status == AnimationStatus.completed) {
          _cleanRouteListener();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _scheduleHydration();
          });
        }
      };
      animation.addStatusListener(_routeStatusListener!);

      _hydrationFallbackTimer?.cancel();
      _hydrationFallbackTimer = Timer(const Duration(milliseconds: 520), () {
        if (mounted && !_hydrated) {
          _cleanRouteListener();
          _scheduleHydration();
        }
      });
    }
  }

  void _cleanRouteListener() {
    _hydrationFallbackTimer?.cancel();
    _hydrationFallbackTimer = null;
    if (_routeAnimation != null && _routeStatusListener != null) {
      _routeAnimation!.removeStatusListener(_routeStatusListener!);
      _routeStatusListener = null;
      _routeAnimation = null;
    }
  }

  void _scheduleHydration() {
    if (_hydrated || !mounted) return;
    _hydrated = true;
    _cleanRouteListener();
    _syncSpatialAmbient();
    unawaited(_loadDetails());
  }

  void _syncSpatialAmbient() {
    if (!mounted) return;
    final ambientUri = _item.backdropUri ?? _item.imageUri;
    SpatialAmbientController.instance.update(
      itemId: _item.id,
      imageUri: ambientUri,
      imageHeaders: _item.imageHeaders,
      paletteSeed: _item.id.hashCode.abs(),
    );
  }

  void _onScroll() {
    if (_scrollController.hasClients) {
      final offset = _scrollController.offset;
      final show = offset > 160;
      if (_showScrolledTitleNotifier.value != show) {
        _showScrolledTitleNotifier.value = show;
      }
      _flightScrollOffset?.value = offset;
    }
  }

  @override
  void dispose() {
    _cleanRouteListener();
    _showScrolledTitleNotifier.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  bool get _isSeriesOrSeason =>
      _item.kind == MediaItemKind.series || _item.kind == MediaItemKind.season;

  Map<int, List<MediaItem>> get _seasonEpisodeMap {
    final map = <int, List<MediaItem>>{};
    for (final ep in _episodes) {
      final seasonNum = ep.parentIndexNumber ?? 1;
      map.putIfAbsent(seasonNum, () => []).add(ep);
    }
    return map;
  }

  List<int> get _availableSeasonNumbers {
    final numbers = _seasonEpisodeMap.keys.toList()..sort();
    return numbers.isEmpty ? [1] : numbers;
  }

  Future<void> _loadDetails({
    bool forceRefresh = false,
    bool force = false,
  }) async {
    final account = widget.account;
    if (account == null || _item.isLocal) return;
    if (_loadingDetails && !force) return;
    setState(() {
      _loadingDetails = true;
      _detailError = null;
      _similarError = null;
    });
    final service = ref.read(mediaLibraryProvider);
    try {
      final detailsFuture = service.getItem(
        account,
        widget.initialItem.id,
        forceRefresh: forceRefresh,
      );
      final similarFuture =
          _item.kind == MediaItemKind.movie ||
              _item.kind == MediaItemKind.series
          ? service.getSimilar(account, _item.id)
          : Future.value(const <MediaItem>[]);

      final episodesFuture = _isSeriesOrSeason
          ? service.getEpisodesForSeries(
              account,
              seriesId: _item.seriesId ?? _item.id,
              forceRefresh: forceRefresh,
            )
          : Future.value(const <MediaItem>[]);

      final collectionsFuture = !_item.isLocal
          ? service.getCollectionsForItem(
              account,
              widget.initialItem.id,
              forceRefresh: forceRefresh,
            )
          : Future.value(const <MediaItem>[]);

      final details = await detailsFuture;
      final similar = await similarFuture;
      final episodes = await episodesFuture;
      final collections = await collectionsFuture;

      List<MediaItem> collectionItems = const [];
      if (collections.isNotEmpty) {
        try {
          collectionItems = await service.getCollectionItems(
            account,
            collections.first.id,
            forceRefresh: forceRefresh,
          );
        } catch (error) {
          debugPrint('[detail] load collection items failed: $error');
        }
      }

      if (!mounted) return;
      setState(() {
        _item = details;
        if (details.mediaSources.isNotEmpty) {
          if (_selectedMediaSourceId == null ||
              details.mediaSources.every(
                (s) => s.id != _selectedMediaSourceId,
              )) {
            _selectedMediaSourceId = details.mediaSources.first.id;
          }
        }
        _similarItems = similar;
        _episodes = episodes;
        _collections = collections;
        _collectionItems = collectionItems;
        if (episodes.isNotEmpty) {
          final seasons = _availableSeasonNumbers;
          if (!seasons.contains(_selectedSeasonNumber)) {
            _selectedSeasonNumber = seasons.first;
          }
        }
      });
      _syncSpatialAmbient();
    } on MediaLibraryException catch (error) {
      if (mounted) setState(() => _detailError = error.message);
    } finally {
      if (mounted) setState(() => _loadingDetails = false);
    }
  }

  Future<void> _playItem(
    MediaItem targetItem, {
    bool fromBeginning = false,
    bool? forceExternalPlayer,
  }) async {
    var resolvedTarget = targetItem;
    if ((resolvedTarget.kind == MediaItemKind.series ||
            resolvedTarget.kind == MediaItemKind.season) &&
        _episodes.isNotEmpty) {
      final seasonEpisodes =
          _seasonEpisodeMap[_selectedSeasonNumber] ?? _episodes;
      if (fromBeginning) {
        resolvedTarget = seasonEpisodes.isNotEmpty
            ? seasonEpisodes.first
            : _episodes.first;
      } else {
        resolvedTarget =
            _episodes
                .where((ep) => ep.resumePosition > Duration.zero)
                .firstOrNull ??
            seasonEpisodes.where((ep) => !ep.played).firstOrNull ??
            _episodes.where((ep) => !ep.played).firstOrNull ??
            (seasonEpisodes.isNotEmpty
                ? seasonEpisodes.first
                : _episodes.first);
      }
    }
    setState(() {
      _planningPlayback = true;
      _planningEpisodeId = resolvedTarget.id;
      _playbackError = null;
    });
    try {
      final coordinator = ref.read(globalPlaybackCoordinatorProvider.notifier);
      final livePos = fromBeginning
          ? Duration.zero
          : coordinator.getEffectivePosition(resolvedTarget.id);
      final effectiveTarget =
          (livePos != null && livePos > resolvedTarget.resumePosition)
          ? resolvedTarget.copyWith(resumePosition: livePos)
          : resolvedTarget;
      final prepared = await ref
          .read(playbackPreparationProvider)
          .prepare(
            widget.account,
            effectiveTarget,
            fromBeginning: fromBeginning,
            startPosition: livePos,
            mediaSourceId: resolvedTarget.id == _item.id
                ? _selectedMediaSourceId
                : null,
          );
      if (!mounted) return;

      final shouldUseExternal =
          forceExternalPlayer ?? prepared.settings.useExternalPlayer;
      if (shouldUseExternal) {
        final service = ref.read(externalPlayerServiceProvider);
        final launched = await service.launch(
          prepared.plan,
          executablePath: prepared.settings.externalPlayerPath,
          seekPosition: fromBeginning ? Duration.zero : null,
          title: prepared.item.name,
        );
        if (!mounted) return;
        if (launched) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('已在外部播放器中启动《${prepared.item.name}》')),
          );
          if (!prepared.item.isLocal) await _loadDetails(forceRefresh: true);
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
        skipIntroPreferences: prepared.settings.skipIntroPreferences,
        danmakuPreferences: prepared.settings.danmakuPreferences,
        enableMiniPlayer: prepared.settings.enableMiniPlayer,
        longPressSpeed: prepared.settings.longPressSpeed,
        ref: ref,
      );
      if (mounted && !targetItem.isLocal) {
        await _loadDetails(forceRefresh: true);
      }
    } on PlaybackServiceException catch (error) {
      if (mounted) setState(() => _playbackError = error.message);
    } on Object catch (error) {
      if (mounted) setState(() => _playbackError = '$error');
    } finally {
      if (mounted) {
        setState(() {
          _planningPlayback = false;
          _planningEpisodeId = null;
        });
      }
    }
  }

  bool get _playable =>
      _item.kind == MediaItemKind.movie ||
      _item.kind == MediaItemKind.episode ||
      _item.kind == MediaItemKind.video ||
      _item.kind == MediaItemKind.audio ||
      _item.kind == MediaItemKind.series ||
      _item.kind == MediaItemKind.season;

  bool get _canMarkPlayed =>
      _playable ||
      _item.kind == MediaItemKind.series ||
      _item.kind == MediaItemKind.season;

  Future<void> _toggleFavorite() async {
    final account = widget.account;
    if (account == null || _item.isLocal) return;
    if (_updatingFavorite) return;
    final target = !_item.favorite;
    setState(() => _updatingFavorite = true);
    try {
      await ref
          .read(mediaLibraryProvider)
          .setFavorite(account, _item.id, favorite: target);
      if (!mounted) return;
      setState(() => _item = _item.copyWith(favorite: target));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(target ? '已加入收藏' : '已取消收藏')));
    } on MediaLibraryException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('更新收藏失败：${error.message}')));
    } finally {
      if (mounted) setState(() => _updatingFavorite = false);
    }
  }

  Future<void> _togglePlayed() async {
    final account = widget.account;
    if (account == null || _item.isLocal) return;
    if (_updatingPlayed) return;
    final target = !_item.played;
    setState(() => _updatingPlayed = true);
    try {
      await ref
          .read(mediaLibraryProvider)
          .setPlayed(account, _item.id, played: target);
      if (!mounted) return;
      setState(
        () => _item = _item.copyWith(
          played: target,
          resumePosition: target ? Duration.zero : _item.resumePosition,
        ),
      );
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(target ? '已标记为已观看' : '已标记为未观看')));
    } on MediaLibraryException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('更新观看状态失败：${error.message}')));
    } finally {
      if (mounted) setState(() => _updatingPlayed = false);
    }
  }

  Future<void> _openIdentifyDialog() async {
    final account = widget.account;
    if (account == null || _item.isLocal) return;
    final updated = await peekShowDialog<bool>(
      context: context,
      builder: (context) => IdentifyDialog(account: account, item: _item),
    );
    if (updated == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已向服务器提交识别匹配，正在重新加载《${_item.name}》...')),
      );
      await _loadDetails(forceRefresh: true);
    }
  }

  Future<void> _openBatchDownloadDialog() async {
    final account = widget.account;
    if (account == null || _item.isLocal) return;

    final count = await peekShowDialog<int>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: BatchDownloadSheet(
          item: _item,
          episodes: _episodes,
          account: account,
        ),
      ),
    );

    if (count != null && count > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: AppColors.spotlight,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                '已添加 $count 个任务至离线下载中心',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  Future<void> _openSimilar(MediaItem item) async {
    await AppRoutes.openMediaDetail(
      context,
      account: widget.account,
      item: item,
    );
  }

  void _scrollToCollection() {
    final context = _collectionSectionKey.currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  Future<void> _openCollectionItem(MediaItem item) async {
    if (item.id == _item.id) return;
    await AppRoutes.openMediaDetail(
      context,
      account: widget.account,
      item: item,
    );
  }

  Future<void> _openPerson(MediaPerson person) async {
    final account = widget.account;
    if (account == null) return;
    await AppRoutes.openPersonWorks(
      context,
      account: account,
      person: person,
      onOpen: _openPersonWork,
    );
  }

  void _openPersonWork(MediaItem item) {
    unawaited(
      AppRoutes.openMediaDetail(context, account: widget.account, item: item),
    );
  }

  Future<void> _openTagWorks(String tag) async {
    await peekShowDialog<void>(
      context: context,
      builder: (dialogContext) => TagWorksDialog(
        account: widget.account,
        tag: tag,
        onOpenMedia: (work) {
          Navigator.of(dialogContext).pop();
          unawaited(
            AppRoutes.openMediaDetail(
              context,
              account: widget.account,
              item: work,
            ),
          );
        },
        onOpenInLibrary: widget.account == null
            ? null
            : () {
                Navigator.of(dialogContext).pop();
                AppRoutes.openMediaLibrary(
                  context: context,
                  account: widget.account,
                  initialTag: tag,
                  onGoHome: () =>
                      Navigator.of(context).popUntil((route) => route.isFirst),
                );
              },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(globalPlaybackCoordinatorProvider, (prev, next) {
      final wasActive =
          prev?.mode == PlaybackPresentationMode.mini ||
          prev?.mode == PlaybackPresentationMode.window ||
          prev?.mode == PlaybackPresentationMode.full;
      if (wasActive && next.mode == PlaybackPresentationMode.hidden) {
        if (mounted && !_item.isLocal) {
          unawaited(_loadDetails(forceRefresh: true));
          Future.delayed(const Duration(milliseconds: 800), () {
            if (mounted && !_item.isLocal) {
              unawaited(_loadDetails(forceRefresh: true, force: true));
            }
          });
        }
      }
    });
    final currentSeasonEpisodes =
        _seasonEpisodeMap[_selectedSeasonNumber] ??
        (_episodes.isNotEmpty ? _episodes : const <MediaItem>[]);

    return PopScope<MediaItem>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.of(context).pop(_item);
      },
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        body: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: DetailStageBackdrop(
                  item: _item,
                  scrollController: _scrollController,
                ),
              ),
            ),
            PeekSmoothScroll(
              controller: _scrollController,
              child: CustomScrollView(
                controller: _scrollController,
                slivers: [
                  SliverToBoxAdapter(
                    child: DetailHeroSection(
                      item: _item,
                      collectionName: _collections.firstOrNull?.name,
                      onTapCollection: _scrollToCollection,
                      onTapTag: _openTagWorks,
                      loading: _loadingDetails,
                      playable: _playable,
                      planningPlayback:
                          _planningPlayback &&
                          (_planningEpisodeId == _item.id ||
                              _planningEpisodeId == null),
                      updatingFavorite: _updatingFavorite,
                      updatingPlayed: _updatingPlayed,
                      canMarkPlayed: _canMarkPlayed,
                      showUserStateActions: !_item.isLocal,
                      onPlay: () => _playItem(_item),
                      onPlayFromBeginning: () =>
                          _playItem(_item, fromBeginning: true),
                      onPlayExternal: () =>
                          _playItem(_item, forceExternalPlayer: true),
                      onToggleFavorite: _toggleFavorite,
                      onTogglePlayed: _togglePlayed,
                      onIdentify: !_item.isLocal && widget.account != null
                          ? _openIdentifyDialog
                          : null,
                      onDownload: !_item.isLocal && widget.account != null
                          ? _openBatchDownloadDialog
                          : null,
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: FlightChoreographedEntrance(
                      start: 0.18,
                      end: 0.72,
                      slideY: 18.0,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1240),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(24, 24, 24, 64),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_detailError != null)
                                  DetailNotice(
                                    message: _detailError!,
                                    actionLabel: '重新读取',
                                    onAction: _loadDetails,
                                  ),
                                if (_playbackError != null)
                                  DetailNotice(
                                    message: _playbackError!,
                                    actionLabel: '重试播放',
                                    onAction: () => _playItem(_item),
                                    error: true,
                                  ),
                                if (_detailError != null ||
                                    _playbackError != null)
                                  const SizedBox(height: 20),

                                // Staged across the flight, one group per
                                // frame. Delaying the column as a single
                                // block did not help: the whole below-hero
                                // tree was still built in one go (measured
                                // 15-17 ms of UI thread), it just happened
                                // one frame later. Splitting it is what keeps
                                // every frame under budget.
                                FlightStaged(
                                  frameDelay: 0,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (_isSeriesOrSeason &&
                                          _episodes.isNotEmpty) ...[
                                        EpisodePickerSection(
                                          item: _item,
                                          seasonNumbers:
                                              _availableSeasonNumbers,
                                          selectedSeason: _selectedSeasonNumber,
                                          episodes: currentSeasonEpisodes,
                                          planningEpisodeId: _planningEpisodeId,
                                          onSelectSeason: (season) {
                                            setState(
                                              () => _selectedSeasonNumber =
                                                  season,
                                            );
                                          },
                                          onPlayEpisode: (ep) => _playItem(ep),
                                        ),
                                        const SizedBox(height: 32),
                                      ],
                                      OverviewAndSpecsBento(
                                        item: _item,
                                        selectedMediaSourceId:
                                            _selectedMediaSourceId,
                                        onTapTag: _openTagWorks,
                                        onSelectMediaSource: (id) {
                                          setState(
                                            () => _selectedMediaSourceId = id,
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                                FlightStaged(
                                  frameDelay: 1,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (_collections.isNotEmpty) ...[
                                        const SizedBox(height: 32),
                                        CollectionSection(
                                          key: _collectionSectionKey,
                                          currentItem: _item,
                                          collection: _collections.first,
                                          items: _collectionItems,
                                          onOpenItem: _openCollectionItem,
                                        ),
                                      ],
                                      if (_item.people.isNotEmpty) ...[
                                        const SizedBox(height: 32),
                                        CastSection(
                                          people: _item.people,
                                          onOpen: _openPerson,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                FlightStaged(
                                  frameDelay: 2,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (_similarItems.isNotEmpty) ...[
                                        const SizedBox(height: 32),
                                        SimilarSection(
                                          items: _similarItems,
                                          onOpen: _openSimilar,
                                        ),
                                      ] else if (_similarError != null) ...[
                                        const SizedBox(height: 20),
                                        DetailNotice(
                                          message: '相似推荐暂时无法读取：$_similarError',
                                          actionLabel: '重试',
                                          onAction: _loadDetails,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ValueListenableBuilder<bool>(
                valueListenable: _showScrolledTitleNotifier,
                builder: (context, showScrolledTitle, _) =>
                    DetailFloatingNavBar(
                      item: _item,
                      showTitle: showScrolledTitle,
                      onBack: () => Navigator.of(context).pop(_item),
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
