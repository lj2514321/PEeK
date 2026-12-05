import 'dart:async';

import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/app/app_routes.dart';
import 'package:embyplayer/src/core/diagnostics/interaction_trace_log.dart';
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
  bool _loadStarted = false;
  bool _loadingInFlight = false;
  int _loadGeneration = 0;
  bool _favoriteDirty = false;
  bool _playedDirty = false;
  final Completer<void> _uiReadyCompleter = Completer<void>();
  final Object _traceToken = Object();
  final Stopwatch _traceWatch = Stopwatch();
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
    if (!widget.isWarmup && InteractionTraceLog.instance.isEnabled) {
      _traceWatch.start();
      InteractionTraceLog.instance.registerDetailSession(
        _traceToken,
        _buildTraceSnapshot,
      );
      InteractionTraceLog.instance.record('detail_init', {
        'itemId': widget.initialItem.id,
        'kind': widget.initialItem.kind.name,
        'hasInitialOverview':
            widget.initialItem.overview != null &&
            widget.initialItem.overview!.isNotEmpty,
        'initialPeopleCount': widget.initialItem.people.length,
      });
    }
  }

  Map<String, Object?> _buildTraceSnapshot() {
    final route = ModalRoute.of(context);
    final anim = route?.animation;
    final hasClients =
        _scrollController.hasClients && _scrollController.positions.length == 1;
    final pos = hasClients ? _scrollController.position : null;
    return {
      'itemId': _item.id,
      'loadingDetails': _loadingDetails,
      'loadingInFlight': _loadingInFlight,
      'uiReady': _uiReadyCompleter.isCompleted,
      'routeOffstage': route?.offstage,
      'routeIsCurrent': route?.isCurrent,
      'animStatus': anim?.status.name,
      if (anim != null) 'animValue': (anim.value * 1000).round() / 1000.0,
      'hasScrollClients': hasClients,
      if (pos != null) 'scrollOffset': pos.pixels.round(),
      if (pos != null) 'maxScrollExtent': pos.maxScrollExtent.round(),
      if (pos != null) 'viewportHeight': pos.viewportDimension.round(),
      'peopleCount': _item.people.length,
      'collectionCount': _collections.length,
      'collectionItemsCount': _collectionItems.length,
      'similarCount': _similarItems.length,
      'episodesCount': _episodes.length,
      'hasDetailError': _detailError != null,
    };
  }

  void _trace(String event, [Map<String, Object?> fields = const {}]) {
    if (widget.isWarmup || !InteractionTraceLog.instance.isEnabled) return;
    InteractionTraceLog.instance.record(event, {
      'elapsedMs': _traceWatch.elapsedMilliseconds,
      ...fields,
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _flightScrollOffset = PeekSharedFlight.scrollOffsetOf(context);
    _subscribeRouteAnimation();
  }

  void _subscribeRouteAnimation() {
    if (widget.isWarmup ||
        (widget.initialItem.kind == MediaItemKind.person &&
            widget.account != null)) {
      return;
    }

    // Start network fetches immediately so slow secondary endpoints do not add
    // another ~460 ms of transition wait before work even begins; UI commits
    // wait on `_uiReadyCompleter` so the 440 ms route flight stays untouched.
    if (!_loadStarted) {
      _loadStarted = true;
      _syncSpatialAmbient();
      unawaited(_loadDetails());
    }

    if (_uiReadyCompleter.isCompleted) {
      return;
    }

    if (AppMotion.isTest) {
      _markUiReady(reason: 'isTest');
      return;
    }

    final modalRoute = ModalRoute.of(context);
    final animation = modalRoute?.animation;
    final isOffstage = modalRoute?.offstage ?? false;
    _trace('detail_route_sub', {
      'offstage': isOffstage,
      'animStatus': animation?.status.name,
      if (animation != null)
        'animValue': (animation.value * 1000).round() / 1000.0,
      'hasSharedFlight': PeekSharedFlight.routeAnimationOf(context) != null,
    });
    // Flutter builds pushed routes offstage on frame 0 with `animation` bound
    // to `kAlwaysCompleteAnimation` for Hero layout measurement; wait until
    // the real transition finishes rather than treating frame 0 as settled.
    if (animation == null || (!isOffstage && animation.isCompleted)) {
      _markUiReady(reason: animation == null ? 'no_anim' : 'already_completed');
      return;
    }

    if (_routeAnimation == null) {
      _routeAnimation = animation;
      _routeStatusListener = (status) {
        if (status == AnimationStatus.completed &&
            !(ModalRoute.of(context)?.offstage ?? false)) {
          _cleanRouteListener();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _markUiReady(reason: 'anim_completed');
          });
        }
      };
      animation.addStatusListener(_routeStatusListener!);

      if (isOffstage) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _uiReadyCompleter.isCompleted) return;
          final currentRoute = ModalRoute.of(context);
          final currentAnim = currentRoute?.animation;
          if (currentAnim == null ||
              (!(currentRoute?.offstage ?? false) && currentAnim.isCompleted)) {
            _markUiReady(reason: 'post_frame_ready');
          }
        });
      }

      _hydrationFallbackTimer?.cancel();
      _hydrationFallbackTimer = Timer(const Duration(milliseconds: 520), () {
        if (mounted && !_uiReadyCompleter.isCompleted) {
          _cleanRouteListener();
          _markUiReady(reason: 'fallback_timer');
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

  void _markUiReady({String reason = 'unknown'}) {
    final wasCompleted = _uiReadyCompleter.isCompleted;
    _cleanRouteListener();
    if (!wasCompleted) {
      _uiReadyCompleter.complete();
      _trace('detail_ui_ready', {'reason': reason});
    }
    if (mounted) {
      _syncSpatialAmbient();
    }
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
      if (!widget.isWarmup &&
          InteractionTraceLog.instance.isEnabled &&
          _scrollController.positions.length == 1) {
        InteractionTraceLog.instance.recordScrollOffset(
          offset,
          _scrollController.position.maxScrollExtent,
        );
      }
    }
  }

  @override
  void dispose() {
    _trace('detail_dispose');
    if (!widget.isWarmup) {
      InteractionTraceLog.instance.unregisterDetailSession(_traceToken);
    }
    _traceWatch.stop();
    _cleanRouteListener();
    if (!_uiReadyCompleter.isCompleted) {
      _uiReadyCompleter.complete();
    }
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
    if (_loadingInFlight && !force && !forceRefresh) return;

    final gen = ++_loadGeneration;
    _loadingInFlight = true;
    _trace('detail_load_start', {
      'gen': gen,
      'forceRefresh': forceRefresh,
      'uiReady': _uiReadyCompleter.isCompleted,
    });
    if (forceRefresh) {
      _favoriteDirty = false;
      _playedDirty = false;
    }

    var pendingNetwork = 0;
    if (_uiReadyCompleter.isCompleted) {
      if (mounted) {
        setState(() {
          _loadingDetails = true;
          _detailError = null;
          _similarError = null;
        });
      }
    } else {
      unawaited(
        _uiReadyCompleter.future.then((_) {
          if (!mounted || gen != _loadGeneration) return;
          if (pendingNetwork > 0 && !_loadingDetails) {
            setState(() {
              _loadingDetails = true;
              _detailError = null;
              _similarError = null;
            });
          }
        }),
      );
    }

    final service = ref.read(mediaLibraryProvider);
    final itemId = widget.initialItem.id;
    final initialKind = _item.kind;
    final seriesId = _item.seriesId ?? _item.id;
    final isSeriesOrSeason = _isSeriesOrSeason;

    Future<void> loadPrimary() async {
      pendingNetwork++;
      try {
        final details = await service.getItem(
          account,
          itemId,
          forceRefresh: forceRefresh,
        );
        pendingNetwork--;
        _trace('detail_load_part', {
          'part': 'primary',
          'peopleCount': details.people.length,
          'overviewLen': details.overview?.length ?? 0,
        });
        await _uiReadyCompleter.future;
        if (!mounted || gen != _loadGeneration) return;
        setState(() {
          final effectiveFavorite = _favoriteDirty
              ? _item.favorite
              : details.favorite;
          final effectivePlayed = _playedDirty ? _item.played : details.played;
          final effectiveResume = _playedDirty && effectivePlayed
              ? Duration.zero
              : details.resumePosition;
          _item = details.copyWith(
            favorite: effectiveFavorite,
            played: effectivePlayed,
            resumePosition: effectiveResume,
          );
          _detailError = null;
          if (details.mediaSources.isNotEmpty) {
            if (_selectedMediaSourceId == null ||
                details.mediaSources.every(
                  (s) => s.id != _selectedMediaSourceId,
                )) {
              _selectedMediaSourceId = details.mediaSources.first.id;
            }
          }
        });
        _syncSpatialAmbient();
      } on MediaLibraryException catch (error) {
        pendingNetwork--;
        _trace('detail_load_part', {'part': 'primary', 'error': error.message});
        await _uiReadyCompleter.future;
        if (mounted && gen == _loadGeneration) {
          setState(() => _detailError = error.message);
        }
      } catch (error) {
        pendingNetwork--;
        _trace('detail_load_part', {'part': 'primary', 'error': '$error'});
        debugPrint('[detail] load item failed: $error');
      }
    }

    Future<void> loadEpisodes() async {
      if (!isSeriesOrSeason) return;
      pendingNetwork++;
      try {
        final episodes = await service.getEpisodesForSeries(
          account,
          seriesId: seriesId,
          forceRefresh: forceRefresh,
        );
        pendingNetwork--;
        _trace('detail_load_part', {
          'part': 'episodes',
          'count': episodes.length,
        });
        await _uiReadyCompleter.future;
        if (!mounted || gen != _loadGeneration) return;
        setState(() {
          _episodes = episodes;
          if (episodes.isNotEmpty) {
            final seasons = _availableSeasonNumbers;
            if (!seasons.contains(_selectedSeasonNumber)) {
              _selectedSeasonNumber = seasons.first;
            }
          }
        });
      } on MediaLibraryException catch (error) {
        pendingNetwork--;
        _trace('detail_load_part', {
          'part': 'episodes',
          'error': error.message,
        });
        if (error.authenticationExpired) {
          await _uiReadyCompleter.future;
          if (mounted && gen == _loadGeneration) {
            setState(() => _detailError = error.message);
          }
          return;
        }
        debugPrint('[detail] load episodes failed: $error');
      } catch (error) {
        pendingNetwork--;
        _trace('detail_load_part', {'part': 'episodes', 'error': '$error'});
        debugPrint('[detail] load episodes failed: $error');
      }
    }

    Future<void> loadCollections() async {
      if (_item.isLocal) return;
      pendingNetwork++;
      List<MediaItem> collections = const [];
      try {
        collections = await service.getCollectionsForItem(
          account,
          itemId,
          forceRefresh: forceRefresh,
        );
      } catch (error) {
        pendingNetwork--;
        _trace('detail_load_part', {'part': 'collections', 'error': '$error'});
        debugPrint('[detail] load collections failed: $error');
        return;
      }
      pendingNetwork--;
      _trace('detail_load_part', {
        'part': 'collections',
        'count': collections.length,
      });

      await _uiReadyCompleter.future;
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _collections = collections;
        if (collections.isEmpty) {
          _collectionItems = const [];
        }
      });

      if (collections.isEmpty) return;
      pendingNetwork++;
      try {
        final collectionItems = await service.getCollectionItems(
          account,
          collections.first.id,
          forceRefresh: forceRefresh,
        );
        pendingNetwork--;
        _trace('detail_load_part', {
          'part': 'collectionItems',
          'count': collectionItems.length,
        });
        await _uiReadyCompleter.future;
        if (!mounted || gen != _loadGeneration) return;
        setState(() => _collectionItems = collectionItems);
      } catch (error) {
        pendingNetwork--;
        _trace('detail_load_part', {
          'part': 'collectionItems',
          'error': '$error',
        });
        debugPrint('[detail] load collection items failed: $error');
      }
    }

    Future<void> loadSimilar() async {
      if (initialKind != MediaItemKind.movie &&
          initialKind != MediaItemKind.series) {
        return;
      }
      pendingNetwork++;
      try {
        final similar = await service.getSimilar(account, itemId);
        pendingNetwork--;
        _trace('detail_load_part', {
          'part': 'similar',
          'count': similar.length,
        });
        await _uiReadyCompleter.future;
        if (!mounted || gen != _loadGeneration) return;
        setState(() {
          _similarItems = similar;
          _similarError = null;
        });
      } catch (error) {
        pendingNetwork--;
        final message = error is MediaLibraryException
            ? error.message
            : '$error';
        _trace('detail_load_part', {'part': 'similar', 'error': message});
        debugPrint('[detail] load similar failed: $error');
        await _uiReadyCompleter.future;
        if (!mounted || gen != _loadGeneration) return;
        setState(() {
          if (_similarItems.isEmpty) {
            _similarError = message;
          }
        });
      }
    }

    try {
      await Future.wait([
        loadPrimary(),
        loadEpisodes(),
        loadCollections(),
        loadSimilar(),
      ]);
    } finally {
      if (gen == _loadGeneration) {
        _loadingInFlight = false;
        if (mounted && _loadingDetails) {
          setState(() => _loadingDetails = false);
        }
        _trace('detail_load_done', {'gen': gen});
      }
    }
  }

  Future<void> _playItem(
    MediaItem targetItem, {
    bool fromBeginning = false,
    bool? forceExternalPlayer,
  }) async {
    _trace('detail_action_tap', {
      'action': forceExternalPlayer == true
          ? 'play_external'
          : (fromBeginning ? 'play_from_beginning' : 'play'),
      'targetId': targetItem.id,
    });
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
    _trace('detail_action_tap', {'action': 'favorite'});
    final target = !_item.favorite;
    setState(() => _updatingFavorite = true);
    try {
      await ref
          .read(mediaLibraryProvider)
          .setFavorite(account, _item.id, favorite: target);
      if (!mounted) return;
      setState(() {
        _item = _item.copyWith(favorite: target);
        _favoriteDirty = true;
      });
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
    _trace('detail_action_tap', {'action': 'played'});
    final target = !_item.played;
    setState(() => _updatingPlayed = true);
    try {
      await ref
          .read(mediaLibraryProvider)
          .setPlayed(account, _item.id, played: target);
      if (!mounted) return;
      setState(() {
        _item = _item.copyWith(
          played: target,
          resumePosition: target ? Duration.zero : _item.resumePosition,
        );
        _playedDirty = true;
      });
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
                                        RepaintBoundary(
                                          child: EpisodePickerSection(
                                            item: _item,
                                            seasonNumbers:
                                                _availableSeasonNumbers,
                                            selectedSeason:
                                                _selectedSeasonNumber,
                                            episodes: currentSeasonEpisodes,
                                            planningEpisodeId:
                                                _planningEpisodeId,
                                            onSelectSeason: (season) {
                                              setState(
                                                () => _selectedSeasonNumber =
                                                    season,
                                              );
                                            },
                                            onPlayEpisode: (ep) =>
                                                _playItem(ep),
                                          ),
                                        ),
                                        const SizedBox(height: 32),
                                      ],
                                      RepaintBoundary(
                                        child: OverviewAndSpecsBento(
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
                                        RepaintBoundary(
                                          child: CollectionSection(
                                            key: _collectionSectionKey,
                                            currentItem: _item,
                                            collection: _collections.first,
                                            items: _collectionItems,
                                            onOpenItem: _openCollectionItem,
                                          ),
                                        ),
                                      ],
                                      if (_item.people.isNotEmpty) ...[
                                        const SizedBox(height: 32),
                                        RepaintBoundary(
                                          child: CastSection(
                                            people: _item.people,
                                            onOpen: _openPerson,
                                          ),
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
                                        RepaintBoundary(
                                          child: SimilarSection(
                                            items: _similarItems,
                                            onOpen: _openSimilar,
                                          ),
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
                      onBack: () {
                        _trace('detail_action_tap', {'action': 'back'});
                        Navigator.of(context).pop(_item);
                      },
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
