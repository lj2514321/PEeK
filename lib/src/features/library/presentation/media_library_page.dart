import 'dart:async';
import 'dart:math' as math;

import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/app/app_routes.dart';
import 'package:embyplayer/src/core/domain/local_media_library.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/presentation/app_chrome.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:embyplayer/src/core/presentation/peek_tab_interfaces.dart';
import 'package:embyplayer/src/features/library/presentation/media_library_cards.dart';
import 'package:embyplayer/src/features/library/presentation/media_library_controls.dart';
import 'package:embyplayer/src/features/local_library/data/local_media_library_service.dart';
import 'package:embyplayer/src/features/player/data/external_player_service.dart';
import 'package:embyplayer/src/features/player/domain/playback_queue.dart';
import 'package:embyplayer/src/features/player/presentation/global_playback_coordinator.dart';
import 'package:embyplayer/src/features/servers/data/media_library_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'package:embyplayer/src/features/library/presentation/media_library_controls.dart'
    show MediaGridDensity;

class MediaLibraryPage extends ConsumerStatefulWidget {
  const MediaLibraryPage({
    super.key,
    required this.account,
    required this.onGoHome,
    this.localLibraries = const [],
    this.onAddLocalLibrary,
    this.onSessionExpired,
    this.initialTag,
  });

  final AuthenticatedServer? account;
  final VoidCallback onGoHome;
  final List<LocalMediaLibrary> localLibraries;
  final VoidCallback? onAddLocalLibrary;
  final VoidCallback? onSessionExpired;
  final String? initialTag;

  @override
  ConsumerState<MediaLibraryPage> createState() => MediaLibraryPageState();
}

class MediaLibraryPageState extends ConsumerState<MediaLibraryPage>
    implements PeekScrollableTab, PeekRefreshableTab {
  static const _pageSize = 60;

  final _scrollController = SmoothScrollController();
  final Map<String, double> _nodeScrollOffsets = {};
  List<MediaItem> _libraries = const [];
  List<MediaItem> _items = const [];
  List<MediaItem> _path = const [];
  MediaItem? _selectedLibrary;
  bool _userSelectedLibrary = false;
  int _totalItemCount = 0;
  int _nextStartIndex = 0;
  bool _loadingCatalog = false;
  bool _loadingItems = false;
  bool _loadingMore = false;
  String? _error;
  String? _paginationError;
  String? _catalogNotice;
  int _requestGeneration = 0;
  MediaLibrarySort _sort = MediaLibrarySort.nameAscending;
  MediaLibraryKindFilter _kindFilter = MediaLibraryKindFilter.all;
  MediaLibraryStatusFilter _statusFilter = MediaLibraryStatusFilter.all;
  MediaResolutionFilter _resolutionFilter = MediaResolutionFilter.all;
  double? _minCommunityRating;
  int? _productionYear;
  String? _selectedTag;
  List<String> _availableTags = const [];
  bool _collapseBoxSets = false;
  MediaGridDensity _density = MediaGridDensity.standard;
  Set<String> _selectedIds = {};
  bool _selectionMode = false;
  String? _bulkActionLabel;

  @override
  void initState() {
    super.initState();
    _selectedTag = widget.initialTag;
    _scrollController.addListener(_loadMoreNearEnd);
    Future<void>.microtask(_loadCatalog);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MediaLibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.account;
    final current = widget.account;
    final localLibrariesChanged = !sameLocalLibraries(
      oldWidget.localLibraries,
      widget.localLibraries,
    );
    if (previous?.userId != current?.userId ||
        previous?.server.serverId != current?.server.serverId ||
        previous?.accessToken != current?.accessToken ||
        previous?.server.apiBaseUri != current?.server.apiBaseUri ||
        localLibrariesChanged) {
      _loadCatalog();
    }
  }

  void _commitCatalogError(
    String message, {
    required List<MediaItem> libraries,
    required MediaItem? selected,
    required String? catalogNotice,
  }) {
    setState(() {
      if (libraries.isNotEmpty) {
        _libraries = libraries;
        _selectedLibrary = selected;
        _path = selected == null ? const [] : [selected];
        _items = const [];
        _totalItemCount = 0;
        _nextStartIndex = 0;
      }
      _catalogNotice = catalogNotice;
      _error = message;
    });
  }

  String _formatCatalogFallbackNotice({
    required MediaItem failedLocal,
    required LocalMediaLibraryException error,
    required MediaItem fallbackRemote,
  }) {
    final trimmedReason = error.message.replaceFirst(RegExp(r'[。.\s]+$'), '');
    return '本地媒体库「${failedLocal.name}」$trimmedReason，已自动切换至「${fallbackRemote.name}」。';
  }

  Future<void> _loadCatalog({bool forceRefresh = false}) async {
    final account = widget.account;
    final generation = ++_requestGeneration;
    // Capture services synchronously before awaiting so unmounting mid-load never reads ref.
    final localService = ref.read(localMediaLibraryProvider);
    final mediaService = ref.read(mediaLibraryProvider);
    setState(() {
      _loadingCatalog = true;
      _loadingItems = false;
      _loadingMore = false;
      _error = null;
      _paginationError = null;
      _catalogNotice = null;
    });

    List<MediaItem> libraries = const [];
    MediaItem? selected;
    String? catalogNotice;

    try {
      final localLibraries = widget.localLibraries
          .map(localService.libraryItem)
          .toList(growable: false);
      var remoteLibraries = <MediaItem>[];
      if (account != null) {
        try {
          remoteLibraries = await mediaService.getLibraries(
            account,
            forceRefresh: forceRefresh,
          );
          if (!mounted || generation != _requestGeneration) return;
        } on MediaLibraryException catch (error) {
          if (!mounted || generation != _requestGeneration) return;
          if (error.authenticationExpired) widget.onSessionExpired?.call();
          if (localLibraries.isEmpty) rethrow;
          catalogNotice = '远程媒体库暂时无法读取：${error.message}';
        }
      }
      libraries = [...localLibraries, ...remoteLibraries];
      final previousSelection = _selectedLibrary?.id;
      final preserved = libraries.cast<MediaItem?>().firstWhere(
        (library) => library?.id == previousSelection,
        orElse: () => null,
      );
      if (preserved == null) {
        _userSelectedLibrary = false;
      }
      selected = preserved ?? (libraries.isEmpty ? null : libraries.first);

      if (selected == null) {
        setState(() {
          _libraries = const [];
          _selectedLibrary = null;
          _path = const [];
          _items = const [];
          _totalItemCount = 0;
          _nextStartIndex = 0;
          _catalogNotice = catalogNotice;
          _selectionMode = false;
          _selectedIds = {};
        });
        return;
      }

      MediaPage page;
      try {
        page = await _getPage(
          selected,
          limit: _pageSize,
          forceRefresh: forceRefresh,
          localService: localService,
          mediaService: mediaService,
          library: selected,
        );
      } on LocalMediaLibraryException catch (error) {
        if (!mounted || generation != _requestGeneration) return;
        if (!_userSelectedLibrary && remoteLibraries.isNotEmpty) {
          final fallback = remoteLibraries.first;
          final fallbackNotice = _formatCatalogFallbackNotice(
            failedLocal: selected,
            error: error,
            fallbackRemote: fallback,
          );
          catalogNotice = catalogNotice == null
              ? fallbackNotice
              : '$catalogNotice\n$fallbackNotice';
          selected = fallback;
          page = await _getPage(
            fallback,
            limit: _pageSize,
            forceRefresh: forceRefresh,
            localService: localService,
            mediaService: mediaService,
            library: fallback,
          );
        } else {
          rethrow;
        }
      }
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _libraries = libraries;
        _selectedLibrary = selected;
        _path = [selected!];
        _items = page.items;
        _totalItemCount = page.totalRecordCount;
        _nextStartIndex = page.nextStartIndex;
        _catalogNotice = catalogNotice;
        _selectionMode = false;
        _selectedIds = {};
      });
    } on MediaLibraryException catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      if (error.authenticationExpired) widget.onSessionExpired?.call();
      _commitCatalogError(
        error.message,
        libraries: libraries,
        selected: selected,
        catalogNotice: catalogNotice,
      );
    } on LocalMediaLibraryException catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      _commitCatalogError(
        error.message,
        libraries: libraries,
        selected: selected,
        catalogNotice: catalogNotice,
      );
    } finally {
      if (mounted && generation == _requestGeneration) {
        setState(() => _loadingCatalog = false);
        unawaited(_loadTagsForSelectedLibrary());
      }
    }
  }

  Future<void> _loadTagsForSelectedLibrary() async {
    final account = widget.account;
    final library = _selectedLibrary;
    if (account == null || library == null || library.isLocal) {
      if (mounted) setState(() => _availableTags = const []);
      return;
    }
    try {
      final tags = await ref
          .read(mediaLibraryProvider)
          .getTags(account, parentId: library.id);
      if (mounted) setState(() => _availableTags = tags);
    } catch (_) {
      // Tags are an optional enhancement; failures should be silent.
    }
  }

  Future<void> _selectLibrary(MediaItem library) async {
    _userSelectedLibrary = true;
    if (library.id == _selectedLibrary?.id && _path.length == 1) return;
    setState(() {
      _selectedLibrary = library;
      _selectedTag = null;
    });
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    unawaited(_loadTagsForSelectedLibrary());
    await _loadNode(library, path: [library]);
  }

  Future<void> _openItem(MediaItem item) async {
    if (_isBrowsable(item)) {
      if (_scrollController.hasClients && _path.isNotEmpty) {
        _nodeScrollOffsets[_path.last.id] = _scrollController.offset;
      }
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      await _loadNode(item, path: [..._path, item]);
      return;
    }
    if (!mounted) return;
    if (item.imageUri != null) {
      unawaited(
        PeekMediaImage.precache(
          context,
          item.imageUri!,
          headers: item.imageHeaders,
          kind: PeekMediaImageKind.poster,
        ),
      );
    }
    final updatedItem = await AppRoutes.openMediaDetail(
      context,
      account: item.isLocal ? null : widget.account,
      item: item,
    );
    if (!mounted) return;
    if (updatedItem != null) {
      final index = _items.indexWhere((it) => it.id == updatedItem.id);
      if (index != -1) {
        setState(() {
          final next = List<MediaItem>.from(_items);
          next[index] = updatedItem;
          _items = next;
        });
      }
    } else {
      unawaited(_refreshSingleItem(item));
    }
  }

  Future<void> _refreshSingleItem(MediaItem item) async {
    final account = widget.account;
    if (account == null || item.isLocal) return;
    try {
      final fresh = await ref
          .read(mediaLibraryProvider)
          .getItem(account, item.id, forceRefresh: true);
      if (!mounted) return;
      final index = _items.indexWhere((it) => it.id == fresh.id);
      if (index != -1) {
        setState(() {
          final next = List<MediaItem>.from(_items);
          next[index] = fresh;
          _items = next;
        });
      }
    } catch (_) {
      // Ignore background refresh errors
    }
  }

  Future<void> _navigateTo(int index) async {
    if (index < 0 || index >= _path.length || index == _path.length - 1) {
      return;
    }
    final nextPath = _path.sublist(0, index + 1);
    final savedOffset = _nodeScrollOffsets[nextPath.last.id];
    await _loadNode(nextPath.last, path: nextPath);
    if (savedOffset != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        final maxScroll = _scrollController.position.maxScrollExtent;
        final clamped = savedOffset.clamp(0.0, maxScroll);
        if ((_scrollController.offset - clamped).abs() > 0.5) {
          _scrollController.jumpTo(clamped);
        }
      });
    }
  }

  Future<void> _loadNode(
    MediaItem node, {
    required List<MediaItem> path,
    bool forceRefresh = false,
  }) async {
    final generation = ++_requestGeneration;
    setState(() {
      _path = path;
      _items = const [];
      _totalItemCount = 0;
      _nextStartIndex = 0;
      _loadingItems = true;
      _loadingMore = false;
      _error = null;
      _paginationError = null;
      _selectionMode = false;
      _selectedIds = {};
    });

    try {
      final page = await _getPage(
        node,
        limit: _pageSize,
        forceRefresh: forceRefresh,
      );
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _items = page.items;
        _totalItemCount = page.totalRecordCount;
        _nextStartIndex = page.nextStartIndex;
      });
      unawaited(_precacheUpcomingPosters(page.items));
    } on MediaLibraryException catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      if (error.authenticationExpired) widget.onSessionExpired?.call();
      setState(() => _error = error.message);
    } on LocalMediaLibraryException catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted && generation == _requestGeneration) {
        setState(() => _loadingItems = false);
      }
    }
  }

  Future<void> _precacheUpcomingPosters(List<MediaItem> items) async {
    if (!mounted) return;
    final targets = items
        .where((item) => item.imageUri != null)
        .take(12)
        .toList(growable: false);
    const batchSize = 4;
    for (var start = 0; start < targets.length; start += batchSize) {
      if (!mounted) return;
      final end = math.min(start + batchSize, targets.length);
      final batch = targets.sublist(start, end);
      await Future.wait(
        batch.map(
          (item) => PeekMediaImage.precache(
            context,
            item.imageUri!,
            headers: item.imageHeaders,
            kind: PeekMediaImageKind.poster,
          ).catchError((_) {}),
        ),
      );
    }
  }

  void _loadMoreNearEnd() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 700) {
      _loadMore();
    }
  }

  @override
  void refreshOnReconnect() {
    if (!mounted) return;
    if (_error != null || _libraries.isEmpty) {
      unawaited(_loadCatalog(forceRefresh: true));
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

  Future<void> _loadMore() async {
    if (_path.isEmpty ||
        _loadingCatalog ||
        _loadingItems ||
        _loadingMore ||
        _nextStartIndex >= _totalItemCount) {
      return;
    }
    final generation = _requestGeneration;
    final node = _path.last;
    setState(() {
      _loadingMore = true;
      _paginationError = null;
    });

    try {
      final page = await _getPage(
        node,
        startIndex: _nextStartIndex,
        limit: _pageSize,
      );
      if (!mounted || generation != _requestGeneration) return;
      final existingIds = _items.map((item) => item.id).toSet();
      setState(() {
        _items = [
          ..._items,
          ...page.items.where((item) => existingIds.add(item.id)),
        ];
        _totalItemCount = page.totalRecordCount;
        _nextStartIndex = page.nextStartIndex;
      });
      unawaited(_precacheUpcomingPosters(page.items));
    } on MediaLibraryException catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      if (error.authenticationExpired) widget.onSessionExpired?.call();
      setState(() => _paginationError = error.message);
    } on LocalMediaLibraryException catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() => _paginationError = error.message);
    } finally {
      if (mounted && generation == _requestGeneration) {
        setState(() => _loadingMore = false);
      }
    }
  }

  Future<MediaPage> _getPage(
    MediaItem node, {
    int startIndex = 0,
    int limit = _pageSize,
    bool forceRefresh = false,
    LocalMediaLibraryService? localService,
    MediaLibraryService? mediaService,
    MediaItem? library,
  }) {
    if (node.isLocal) {
      final LocalMediaLibraryService resolvedLocal =
          localService ?? ref.read(localMediaLibraryProvider);
      return resolvedLocal.getItems(
        node,
        startIndex: startIndex,
        limit: limit,
        sort: _sort,
        kind: _kindFilter,
        status: _statusFilter,
        productionYear: _productionYear,
      );
    }
    final account = widget.account;
    if (account == null) {
      throw const MediaLibraryException('请先登录对应的媒体服务器。');
    }
    final MediaLibraryService resolvedMedia =
        mediaService ?? ref.read(mediaLibraryProvider);
    return resolvedMedia.getItems(
      account,
      parentId: node.id,
      collectionType:
          library?.collectionType ??
          _selectedLibrary?.collectionType ??
          node.collectionType,
      startIndex: startIndex,
      limit: limit,
      sort: _sort,
      kind: _kindFilter,
      status: _statusFilter,
      resolution: _resolutionFilter,
      minCommunityRating: _minCommunityRating,
      productionYear: _productionYear,
      tag: _selectedTag,
      collapseBoxSets: _collapseBoxSets,
      forceRefresh: forceRefresh,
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
        final item = prev?.item;
        if (item != null) {
          unawaited(_refreshSingleItem(item));
          Future.delayed(const Duration(milliseconds: 800), () {
            if (mounted) {
              unawaited(_refreshSingleItem(item));
            }
          });
        }
      }
    });
    final account = widget.account;

    if (_loadingCatalog && _libraries.isEmpty) {
      return const LoadingLibraryView();
    }

    if (_error != null && _libraries.isEmpty) {
      return LibraryMessageView(
        icon: Icons.cloud_off_rounded,
        title: '媒体库读取失败',
        message: _error!,
        actionLabel: '重新加载',
        onAction: _loadCatalog,
      );
    }

    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = screenWidth < 720 ? 20.0 : 32.0;
    const maxContentWidth = 1440.0;
    final horizontalMargin = math.max(
      horizontalPadding,
      (screenWidth - maxContentWidth) / 2.0,
    );

    final effectiveGridWidth = math.max(
      300.0,
      screenWidth.clamp(0.0, maxContentWidth) - horizontalMargin * 2,
    );
    final baseColumns = switch (effectiveGridWidth) {
      < 440 => 2,
      < 660 => 3,
      < 900 => 4,
      < 1140 => 5,
      < 1400 => 6,
      _ => 7,
    };
    final densityOffset = switch (_density) {
      MediaGridDensity.spacious => -1,
      MediaGridDensity.standard => 0,
      MediaGridDensity.compact => 1,
    };
    final columns = (baseColumns + densityOffset).clamp(2, 8);
    final spacing = switch (_density) {
      MediaGridDensity.spacious => 20.0,
      MediaGridDensity.standard => 16.0,
      MediaGridDensity.compact => 8.0,
    };
    final childAspectRatio = switch (_density) {
      MediaGridDensity.spacious => 0.60,
      MediaGridDensity.standard => 0.62,
      MediaGridDensity.compact => 0.64,
    };

    final selectedItems = _items
        .where((item) => _selectedIds.contains(item.id))
        .toList(growable: false);
    final favoriteTarget =
        selectedItems.isEmpty || !selectedItems.every((item) => item.favorite);
    final playedTarget =
        selectedItems.isEmpty || !selectedItems.every((item) => item.played);
    final topInset = ShellChromeInsets.topOf(context);
    return RefreshIndicator(
      edgeOffset: topInset,
      onRefresh: () => _loadCatalog(forceRefresh: true),
      child: Stack(
        children: [
          PeekSmoothScroll(
            controller: _scrollController,
            child: CustomScrollView(
              key: const PageStorageKey('media-library-scroll-view'),
              controller: _scrollController,
              scrollCacheExtent: const ScrollCacheExtent.pixels(600),
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalMargin,
                    28 + topInset,
                    horizontalMargin,
                    _items.isEmpty ? (_selectionMode ? 120 : 48) : 18,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LibraryHeader(
                          account: account,
                          localLibraryCount: widget.localLibraries.length,
                          onRefresh: () => _loadCatalog(forceRefresh: true),
                        ),
                        const SizedBox(height: 28),
                        if (_catalogNotice != null) ...[
                          LibraryInlineError(
                            message: _catalogNotice!,
                            onRetry: () => _loadCatalog(forceRefresh: true),
                          ),
                          const SizedBox(height: 18),
                        ],
                        if (_libraries.isEmpty)
                          LibraryMessageView(
                            icon: Icons.create_new_folder_rounded,
                            title: account == null ? '还没有媒体库' : '没有可见媒体库',
                            message: account == null
                                ? '添加电脑或局域网共享文件夹，也可以返回首页连接 Jellyfin / Emby。'
                                : '添加本地文件夹，或检查当前用户的服务器媒体库权限。',
                            actionLabel: '添加本地媒体库',
                            onAction: widget.onAddLocalLibrary,
                            embedded: true,
                          )
                        else ...[
                          LibrarySectionLabel(
                            eyebrow: 'COLLECTIONS',
                            title: '我的媒体库',
                            detail: '${_libraries.length} 个可访问媒体库',
                          ),
                          const SizedBox(height: 14),
                          LibrarySelector(
                            libraries: _libraries,
                            selectedId: _selectedLibrary?.id,
                            onSelected: _selectLibrary,
                          ),
                          const SizedBox(height: 32),
                          if (_path.isNotEmpty) ...[
                            LibraryBreadcrumb(
                              path: _path,
                              onSelected: _navigateTo,
                            ),
                            const SizedBox(height: 16),
                          ],
                          LibrarySectionLabel(
                            eyebrow: 'BROWSE',
                            title: _path.isEmpty ? '媒体内容' : _path.last.name,
                            detail: _loadingItems
                                ? '正在同步'
                                : '已加载 ${_items.length} / $_totalItemCount 项',
                          ),
                          const SizedBox(height: 12),
                          LibraryToolbar(
                            key: const ValueKey('library-toolbar'),
                            sort: _sort,
                            density: _density,
                            activeFilterCount: _activeFilterCount,
                            onSortChanged: _changeSort,
                            onFilterPressed: _showFilters,
                            onDensityChanged: _setDensity,
                            onDedupePressed: _openDedupePage,
                            onSelectPressed: _enterSelectionMode,
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 18),
                            LibraryInlineError(
                              message: _error!,
                              onRetry: _path.isEmpty
                                  ? _loadCatalog
                                  : () => _reloadCurrentNode(),
                            ),
                          ] else if (_loadingItems || _loadingCatalog) ...[
                            const SizedBox(height: 18),
                            const ItemsLoadingGrid(),
                          ] else if (_items.isEmpty) ...[
                            const SizedBox(height: 18),
                            EmptyLibraryView(
                              filtered: _activeFilterCount > 0,
                              onClearFilters: _activeFilterCount > 0
                                  ? () async {
                                      setState(() {
                                        _kindFilter =
                                            MediaLibraryKindFilter.all;
                                        _statusFilter =
                                            MediaLibraryStatusFilter.all;
                                        _resolutionFilter =
                                            MediaResolutionFilter.all;
                                        _minCommunityRating = null;
                                        _productionYear = null;
                                        _selectedTag = null;
                                        _collapseBoxSets = false;
                                      });
                                      await _reloadCurrentNode();
                                    }
                                  : null,
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
                if (_libraries.isNotEmpty &&
                    _error == null &&
                    !_loadingItems &&
                    !_loadingCatalog &&
                    _items.isNotEmpty) ...[
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: horizontalMargin),
                    sliver: SliverGrid(
                      key: ValueKey(
                        'media-library-grid-${_density.name}-$columns-${_sort.name}',
                      ),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: spacing,
                        mainAxisSpacing: spacing + 8,
                        childAspectRatio: childAspectRatio,
                      ),
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final item = _items[index];
                        return PeekStaggeredGridItem(
                          key: ValueKey(
                            'lib-item-${_density.name}-$_requestGeneration-$index-${item.id}',
                          ),
                          index: index,
                          columns: columns,
                          child: LibraryMediaCard(
                            item: item,
                            selectionMode: _selectionMode,
                            selected: _selectedIds.contains(item.id),
                            onOpen: () => _openItem(item),
                            onToggleSelection: () => _toggleSelection(item.id),
                            onEnterSelection: () =>
                                _enterSelectionMode(item.id),
                            onDelete: () => _deleteItemDirect(item),
                          ),
                        );
                      }, childCount: _items.length),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalMargin,
                      18,
                      horizontalMargin,
                      _selectionMode ? 120 : 48,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: LibraryPaginationFooter(
                        loadedCount: _items.length,
                        totalCount: _totalItemCount,
                        hasMore: _nextStartIndex < _totalItemCount,
                        loading: _loadingMore,
                        error: _paginationError,
                        onLoadMore: _loadMore,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // Floating sticky action bar at the bottom of the screen
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Center(
              child: AnimatedSlide(
                offset: _selectionMode ? Offset.zero : const Offset(0, 1.5),
                duration: AppMotion.standard,
                curve: AppMotion.enterCurve,
                child: AnimatedOpacity(
                  opacity: _selectionMode ? 1.0 : 0.0,
                  duration: AppMotion.fast,
                  child: IgnorePointer(
                    ignoring: !_selectionMode,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 860),
                      child: LibraryBulkActionBar(
                        key: const ValueKey('bulk-action-bar'),
                        selectedCount: selectedItems.length,
                        allLoadedSelected:
                            _items.isNotEmpty &&
                            selectedItems.length == _items.length,
                        busyLabel: _bulkActionLabel,
                        favoriteTarget: favoriteTarget,
                        playedTarget: playedTarget,
                        showUserStates: _selectedLibrary?.isLocal != true,
                        active: _selectionMode,
                        onSelectAll: _selectAllLoaded,
                        onFavorite: () =>
                            _applyBulkState(favorite: favoriteTarget),
                        onPlayed: () => _applyBulkState(played: playedTarget),
                        onDelete: _deleteSelectedItems,
                        onPlayQueue: _playSelectedItems,
                        onClose: _exitSelectionMode,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _reloadCurrentNode() async {
    if (_path.isEmpty) return _loadCatalog(forceRefresh: true);
    await _loadNode(_path.last, path: _path, forceRefresh: true);
  }

  Future<void> _changeSort(MediaLibrarySort sort) async {
    if (sort == _sort) return;
    setState(() => _sort = sort);
    await _reloadCurrentNode();
  }

  Future<void> _showFilters() async {
    final account = widget.account;
    final library = _selectedLibrary;
    if (_availableTags.isEmpty &&
        account != null &&
        library != null &&
        !library.isLocal) {
      try {
        final tags = await ref
            .read(mediaLibraryProvider)
            .getTags(account, parentId: library.id);
        if (mounted && tags.isNotEmpty) {
          setState(() => _availableTags = tags);
        }
      } catch (error) {
        debugPrint('[media_library] load tags failed: $error');
      }
    }
    if (!mounted) return;

    final result = await peekShow3DDialog<LibraryFilters>(
      context: context,
      builder: (context) => LibraryFilterDialog(
        availableTags: _availableTags,
        initialValue: LibraryFilters(
          kind: _kindFilter,
          status: _statusFilter,
          resolution: _resolutionFilter,
          minCommunityRating: _minCommunityRating,
          productionYear: _productionYear,
          collapseBoxSets: _collapseBoxSets,
          tag: _selectedTag,
        ),
      ),
    );
    if (result == null || !mounted) return;
    if (result.kind == _kindFilter &&
        result.status == _statusFilter &&
        result.resolution == _resolutionFilter &&
        result.minCommunityRating == _minCommunityRating &&
        result.productionYear == _productionYear &&
        result.collapseBoxSets == _collapseBoxSets &&
        result.tag == _selectedTag) {
      return;
    }
    setState(() {
      _kindFilter = result.kind;
      _statusFilter = result.status;
      _resolutionFilter = result.resolution;
      _minCommunityRating = result.minCommunityRating;
      _productionYear = result.productionYear;
      _collapseBoxSets = result.collapseBoxSets;
      _selectedTag = result.tag;
    });
    await _reloadCurrentNode();
  }

  void _setDensity(MediaGridDensity density) {
    if (_density == density) return;
    setState(() => _density = density);
  }

  void _enterSelectionMode([String? itemId]) {
    ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
    setState(() {
      _selectionMode = true;
      if (itemId != null) _selectedIds = {..._selectedIds, itemId};
    });
  }

  void _exitSelectionMode() {
    if (_bulkActionLabel != null) return;
    setState(() {
      _selectionMode = false;
      _selectedIds = {};
    });
  }

  void _toggleSelection(String itemId) {
    setState(() {
      final next = {..._selectedIds};
      if (!next.add(itemId)) next.remove(itemId);
      _selectedIds = next;
    });
  }

  void _selectAllLoaded() {
    setState(() => _selectedIds = _items.map((item) => item.id).toSet());
  }

  Future<void> _applyBulkState({bool? favorite, bool? played}) async {
    final account = widget.account;
    if (account == null || _selectedIds.isEmpty || _bulkActionLabel != null) {
      return;
    }
    final ids = Set<String>.from(_selectedIds);
    final label = favorite != null
        ? favorite
              ? '正在收藏'
              : '正在取消收藏'
        : played == true
        ? '正在标记已观看'
        : '正在标记未观看';
    setState(() => _bulkActionLabel = label);
    try {
      final service = ref.read(mediaLibraryProvider);
      final result = favorite != null
          ? await service.setFavoriteForItems(account, ids, favorite: favorite)
          : await service.setPlayedForItems(account, ids, played: played!);
      if (!mounted) return;
      final error = result.error;
      if (error != null && error.authenticationExpired) {
        widget.onSessionExpired?.call();
      }
      final succeeded = result.succeededIds;
      if (succeeded.isEmpty) {
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('批量操作失败：${error?.message ?? '未知错误'}')),
          );
        return;
      }
      setState(() {
        _items = _items
            .map(
              (item) => succeeded.contains(item.id)
                  ? item.copyWith(
                      played: played,
                      favorite: favorite,
                      resumePosition: played == true
                          ? Duration.zero
                          : item.resumePosition,
                    )
                  : item,
            )
            .toList(growable: false);
        if (result.isComplete) {
          _selectionMode = false;
          _selectedIds = {};
        } else {
          // Keep only the failed items selected so the user can retry them.
          _selectedIds = result.failedIds.toSet();
        }
      });
      final completedLabel = result.isComplete
          ? (favorite != null
                ? favorite
                      ? '已收藏 ${succeeded.length} 项'
                      : '已取消收藏 ${succeeded.length} 项'
                : played == true
                ? '已将 ${succeeded.length} 项标记为已观看'
                : '已将 ${succeeded.length} 项标记为未观看')
          : '已完成 ${succeeded.length} 项，${result.failedIds.length} 项失败，可重试';
      ScaffoldMessenger.of(context)
        ..removeCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(milliseconds: 2500),
            content: Text(completedLabel),
            action: SnackBarAction(
              label: '撤销',
              onPressed: () => _undoBulkState(
                succeeded,
                favorite: favorite == null ? null : !favorite,
                played: played == null ? null : !played,
              ),
            ),
          ),
        );
      if (_statusFilter != MediaLibraryStatusFilter.all) {
        await _reloadCurrentNode();
      }
    } on MediaLibraryException catch (error) {
      if (!mounted) return;
      if (error.authenticationExpired) widget.onSessionExpired?.call();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('批量操作失败：${error.message}')));
    } finally {
      if (mounted) setState(() => _bulkActionLabel = null);
    }
  }

  Future<void> _undoBulkState(
    Set<String> ids, {
    bool? favorite,
    bool? played,
  }) async {
    final account = widget.account;
    if (account == null) return;
    try {
      final service = ref.read(mediaLibraryProvider);
      final result = favorite != null
          ? await service.setFavoriteForItems(account, ids, favorite: favorite)
          : await service.setPlayedForItems(account, ids, played: played!);
      if (!mounted) return;
      if (!result.isComplete) {
        final error = result.error;
        if (error != null && error.authenticationExpired) {
          widget.onSessionExpired?.call();
        }
        await _reloadCurrentNode();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('撤销未完全成功：${result.failedIds.length} 项失败')),
        );
        return;
      }
      await _reloadCurrentNode();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已撤销批量操作')));
    } on MediaLibraryException catch (error) {
      if (!mounted) return;
      if (error.authenticationExpired) widget.onSessionExpired?.call();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('撤销失败：${error.message}')));
    }
  }

  Future<void> _deleteItemDirect(MediaItem item) async {
    final confirm = await peekShowDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认删除该媒体？'),
        content: Text(
          '即将删除媒体条目《${item.name}》。\n'
          '${item.isLocal ? '本地文件将被从磁盘中永久删除。' : '此操作将从媒体服务器中永久删除该条目及关联文件。'}\n'
          '此操作无法撤销。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      if (item.isLocal) {
        // Never delete from the UI: the local service re-validates that the
        // path is still inside an added root before touching the disk.
        await ref.read(localMediaLibraryProvider).deleteItem(item);
      } else if (widget.account != null) {
        final libraryService = ref.read(mediaLibraryProvider);
        await libraryService.deleteItem(widget.account!, item.id);
      }

      if (!mounted) return;
      setState(() {
        _items = _items.where((it) => it.id != item.id).toList(growable: false);
        _totalItemCount = (_totalItemCount - 1)
            .clamp(0, double.infinity)
            .toInt();
      });

      ScaffoldMessenger.of(context)
        ..removeCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text('已成功删除《${item.name}》'),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..removeCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('删除失败：$e')));
    }
  }

  Future<void> _deleteSelectedItems() async {
    final selectedItems = _items
        .where((it) => _selectedIds.contains(it.id))
        .toList();
    if (selectedItems.isEmpty || _bulkActionLabel != null) return;

    final count = selectedItems.length;
    final confirm = await peekShowDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('确认批量删除选中的 $count 项媒体？'),
        content: Text(
          '即将删除已选中的 $count 个媒体条目。\n'
          '此操作将从媒体服务器或本地存储中永久删除这些文件，无法撤销。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _bulkActionLabel = '正在删除');
    int deletedCount = 0;
    final failedNames = <String>[];
    final deletedIds = <String>{};

    try {
      final libraryService = ref.read(mediaLibraryProvider);
      final localService = ref.read(localMediaLibraryProvider);
      for (final item in selectedItems) {
        try {
          if (item.isLocal) {
            await localService.deleteItem(item);
          } else if (widget.account != null) {
            await libraryService.deleteItem(widget.account!, item.id);
          }
          deletedIds.add(item.id);
          deletedCount++;
        } catch (e) {
          // The reason matters here: this path removes local files, and a
          // permission error looks nothing like a 404.
          failedNames.add(item.name);
          debugPrint('[media_library] delete failed for ${item.name}: $e');
        }
      }

      if (!mounted) return;
      setState(() {
        _items = _items
            .where((it) => !deletedIds.contains(it.id))
            .toList(growable: false);
        _totalItemCount = (_totalItemCount - deletedCount)
            .clamp(0, double.infinity)
            .toInt();
        _selectionMode = false;
        _selectedIds = {};
        _bulkActionLabel = null;
      });

      if (deletedCount > 0) {
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 3),
              content: Text(
                failedNames.isEmpty
                    ? '已成功删除 $deletedCount 项媒体'
                    : '已删除 $deletedCount 项媒体，${failedNames.length} 项删除失败',
              ),
            ),
          );
      } else if (failedNames.isNotEmpty) {
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('删除失败：${failedNames.join(", ")}')),
          );
      }
    } finally {
      if (mounted) setState(() => _bulkActionLabel = null);
    }
  }

  Future<void> _playSelectedItems() async {
    final selectedItems = _items
        .where((it) => _selectedIds.contains(it.id))
        .toList();
    if (selectedItems.isEmpty) return;

    final playableItems = selectedItems
        .where(
          (it) =>
              it.kind == MediaItemKind.movie ||
              it.kind == MediaItemKind.episode ||
              it.kind == MediaItemKind.video ||
              it.kind == MediaItemKind.audio,
        )
        .toList(growable: false);

    if (playableItems.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('选中的项目中没有可直接播放的音视频内容。')));
      return;
    }

    final firstItem = playableItems.first;
    try {
      final preparation = ref.read(playbackPreparationProvider);
      final prepared = await preparation.prepare(widget.account, firstItem);
      if (!mounted) return;

      final queue = PlaybackQueue(items: playableItems, currentIndex: 0);

      _exitSelectionMode();

      if (prepared.settings.useExternalPlayer) {
        final service = ref.read(externalPlayerServiceProvider);
        final launched = await service.launch(
          prepared.plan,
          executablePath: prepared.settings.externalPlayerPath,
          title: prepared.item.name,
        );
        if (!mounted) return;
        if (launched) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('已在外部播放器中启动《${prepared.item.name}》')),
          );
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
        queue: queue,
        hardwareDecodingMode: prepared.settings.hardwareDecodingMode,
        maxStreamingBitrate: prepared.settings.maxStreamingBitrate,
        subtitlePreferences: prepared.settings.subtitlePreferences,
        enableMiniPlayer: prepared.settings.enableMiniPlayer,
        longPressSpeed: prepared.settings.longPressSpeed,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('准备播放失败：$e')));
      }
    }
  }

  int get _activeFilterCount =>
      (_kindFilter == MediaLibraryKindFilter.all ? 0 : 1) +
      (_statusFilter == MediaLibraryStatusFilter.all ? 0 : 1) +
      (_resolutionFilter == MediaResolutionFilter.all ? 0 : 1) +
      (_minCommunityRating == null ? 0 : 1) +
      (_productionYear == null ? 0 : 1) +
      (_collapseBoxSets ? 1 : 0) +
      (_selectedTag == null ? 0 : 1);

  void _openDedupePage() {
    AppRoutes.openDedupe(
      context,
      account: widget.account,
      libraryId: _selectedLibrary?.id,
      libraryName: _selectedLibrary?.name,
      initialItems: _items,
    );
  }

  bool _isBrowsable(MediaItem item) {
    return item.kind == MediaItemKind.folder ||
        item.kind == MediaItemKind.series ||
        item.kind == MediaItemKind.season;
  }
}
