import 'dart:async';

import 'package:embyplayer/src/core/presentation/app_chrome.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:embyplayer/src/core/presentation/peek_media_poster_card.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:embyplayer/src/core/presentation/peek_subpage_top_bar.dart';
import 'package:embyplayer/src/features/people/domain/actor_favorite.dart';
import 'package:embyplayer/src/features/people/presentation/actor_favorites_provider.dart';
import 'package:embyplayer/src/features/servers/data/media_library_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _PersonWorkKindFilter {
  all('全部'),
  movie('电影'),
  series('剧集'),
  other('其他');

  const _PersonWorkKindFilter(this.label);

  final String label;

  bool matches(MediaItemKind kind) {
    return switch (this) {
      _PersonWorkKindFilter.all => true,
      _PersonWorkKindFilter.movie => kind == MediaItemKind.movie,
      _PersonWorkKindFilter.series => kind == MediaItemKind.series,
      _PersonWorkKindFilter.other =>
        kind != MediaItemKind.movie && kind != MediaItemKind.series,
    };
  }
}

enum _PersonWorkSort {
  yearDesc('年份 ↓'),
  yearAsc('年份 ↑'),
  ratingDesc('评分 ↓'),
  nameAsc('名称 A–Z');

  const _PersonWorkSort(this.label);

  final String label;
}

class PersonWorksPage extends ConsumerStatefulWidget {
  const PersonWorksPage({
    super.key,
    required this.account,
    required this.person,
    required this.onOpen,
  });

  /// Rendered dimension of the editorial header portrait slot.
  static const double avatarDimension = 80.0;
  static const double _headerTopGap = 20.0;
  static const double _maxContentWidth = 1180.0;
  static const double _horizontalPadding = 24.0;

  /// Exact global rectangle of [_PersonWorksHeader]'s `80x80` avatar in
  /// unscrolled state, shared with [PeekPageRoute] for avatar continuity.
  static Rect avatarRectFor(Size screen, EdgeInsets safePadding) {
    final safeWidth = (screen.width - safePadding.left - safePadding.right)
        .clamp(0.0, double.infinity);
    final contentWidth = safeWidth > _maxContentWidth
        ? _maxContentWidth
        : safeWidth;
    final left =
        safePadding.left +
        (safeWidth - contentWidth) / 2.0 +
        _horizontalPadding;
    final top =
        safePadding.top + AppChrome.windowControlsHeight + _headerTopGap;
    return Rect.fromLTWH(left, top, avatarDimension, avatarDimension);
  }

  final AuthenticatedServer account;
  final MediaPerson person;
  final ValueChanged<MediaItem> onOpen;

  @override
  ConsumerState<PersonWorksPage> createState() => _PersonWorksPageState();
}

class _PersonWorksPageState extends ConsumerState<PersonWorksPage> {
  static const _pageSize = 40;
  static const _maxFilterHydrateItems = 400;

  final _scrollController = SmoothScrollController();
  final _showScrolledTopBar = ValueNotifier<bool>(false);
  ValueNotifier<double>? _flightScrollOffset;
  List<MediaItem> _items = const [];
  int _totalItemCount = 0;
  int _nextStartIndex = 0;
  int _loadGeneration = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hydratingFilter = false;
  String? _error;
  String? _paginationError;
  _PersonWorkKindFilter _kindFilter = _PersonWorkKindFilter.all;
  _PersonWorkSort _sort = _PersonWorkSort.yearDesc;
  bool _onlyUnplayed = false;

  bool get _hasMore =>
      _items.isNotEmpty &&
      _items.length < _totalItemCount &&
      _nextStartIndex > 0;

  bool get _hasActiveClientFilter =>
      _kindFilter != _PersonWorkKindFilter.all ||
      _onlyUnplayed ||
      _sort != _PersonWorkSort.yearDesc;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    Future<void>.microtask(_loadInitial);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _flightScrollOffset = PeekSharedFlight.scrollOffsetOf(context);
  }

  @override
  void dispose() {
    _loadGeneration++;
    _showScrolledTopBar.dispose();
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final offset = _scrollController.offset;
    final showTopBar = offset > 64.0;
    if (_showScrolledTopBar.value != showTopBar) {
      _showScrolledTopBar.value = showTopBar;
    }
    final flightScroll = _flightScrollOffset;
    if (flightScroll != null) {
      flightScroll.value = offset;
    }
    if (!_hasMore || _loadingMore || _paginationError != null) {
      return;
    }
    if (_scrollController.position.extentAfter < 720) {
      unawaited(_loadMore());
    }
  }

  Future<void> _loadInitial({bool forceRefresh = false}) async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
      _paginationError = null;
      _hydratingFilter = false;
    });
    try {
      final page = await ref
          .read(mediaLibraryProvider)
          .getItemsForPerson(
            widget.account,
            personId: widget.person.id,
            limit: _pageSize,
            forceRefresh: forceRefresh,
          );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _items = page.items;
        _totalItemCount = page.totalRecordCount;
        _nextStartIndex = page.nextStartIndex;
      });
    } on MediaLibraryException catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadMore() async {
    if (!_hasMore || _loadingMore) return;
    final generation = _loadGeneration;
    setState(() {
      _loadingMore = true;
      _paginationError = null;
    });
    try {
      final page = await ref
          .read(mediaLibraryProvider)
          .getItemsForPerson(
            widget.account,
            personId: widget.person.id,
            startIndex: _nextStartIndex,
            limit: _pageSize,
          );
      if (!mounted || generation != _loadGeneration) return;
      final knownIds = _items.map((item) => item.id).toSet();
      setState(() {
        _items = [
          ..._items,
          ...page.items.where((item) => knownIds.add(item.id)),
        ];
        _totalItemCount = page.totalRecordCount;
        _nextStartIndex = page.nextStartIndex;
      });
    } on MediaLibraryException catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _paginationError = error.message);
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loadingMore = false);
      }
    }
  }

  Future<void> _ensureAllLoadedForFilter() async {
    if (!_hasMore || _hydratingFilter || _loading) return;
    final generation = _loadGeneration;
    setState(() => _hydratingFilter = true);
    try {
      while (mounted &&
          generation == _loadGeneration &&
          _hasMore &&
          _hasActiveClientFilter &&
          _items.length < _maxFilterHydrateItems) {
        if (_loadingMore) {
          await Future<void>.delayed(const Duration(milliseconds: 60));
          continue;
        }
        final beforeCount = _items.length;
        await _loadMore();
        if (_paginationError != null || _items.length <= beforeCount) {
          break;
        }
      }
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _hydratingFilter = false);
      }
    }
  }

  void _setKindFilter(_PersonWorkKindFilter filter) {
    if (_kindFilter == filter) return;
    setState(() => _kindFilter = filter);
    if (_hasActiveClientFilter && _hasMore) {
      unawaited(_ensureAllLoadedForFilter());
    }
  }

  void _toggleUnplayed() {
    setState(() => _onlyUnplayed = !_onlyUnplayed);
    if (_hasActiveClientFilter && _hasMore) {
      unawaited(_ensureAllLoadedForFilter());
    }
  }

  void _setSort(_PersonWorkSort sort) {
    if (_sort == sort) return;
    setState(() => _sort = sort);
    if (_hasActiveClientFilter && _hasMore) {
      unawaited(_ensureAllLoadedForFilter());
    }
  }

  void _resetFilters() {
    setState(() {
      _kindFilter = _PersonWorkKindFilter.all;
      _onlyUnplayed = false;
      _sort = _PersonWorkSort.yearDesc;
    });
  }

  List<MediaItem> _computeVisibleItems() {
    final filtered = _items
        .where((item) {
          if (!_kindFilter.matches(item.kind)) return false;
          if (_onlyUnplayed && item.played) return false;
          return true;
        })
        .toList(growable: false);

    if (_sort == _PersonWorkSort.yearDesc &&
        _kindFilter == _PersonWorkKindFilter.all &&
        !_onlyUnplayed) {
      return _items;
    }

    final sorted = List<MediaItem>.from(filtered);
    sorted.sort((a, b) {
      switch (_sort) {
        case _PersonWorkSort.yearDesc:
          final yearCompare = _compareNullableInt(
            b.productionYear,
            a.productionYear,
          );
          if (yearCompare != 0) return yearCompare;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case _PersonWorkSort.yearAsc:
          final yearCompare = _compareNullableInt(
            a.productionYear,
            b.productionYear,
          );
          if (yearCompare != 0) return yearCompare;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case _PersonWorkSort.ratingDesc:
          final ratingCompare = _compareNullableDouble(
            b.communityRating,
            a.communityRating,
          );
          if (ratingCompare != 0) return ratingCompare;
          final yearCompare = _compareNullableInt(
            b.productionYear,
            a.productionYear,
          );
          if (yearCompare != 0) return yearCompare;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case _PersonWorkSort.nameAsc:
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      }
    });
    return sorted;
  }

  Map<_PersonWorkKindFilter, int> _computeKindCounts() {
    final counts = <_PersonWorkKindFilter, int>{};
    for (final item in _items) {
      final bucket = switch (item.kind) {
        MediaItemKind.movie => _PersonWorkKindFilter.movie,
        MediaItemKind.series => _PersonWorkKindFilter.series,
        _ => _PersonWorkKindFilter.other,
      };
      counts[bucket] = (counts[bucket] ?? 0) + 1;
    }
    return counts;
  }

  Future<void> _toggleFavorite() async {
    final favorite = ActorFavorite.fromMediaPerson(widget.person);
    final isNowFav = await ref
        .read(actorFavoritesProvider.notifier)
        .toggleFavorite(favorite);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isNowFav
              ? '已将 ${widget.person.name} 加入演员收藏'
              : '已从收藏中移除 ${widget.person.name}',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isFav = ref
        .watch(actorFavoritesProvider)
        .maybeWhen(
          data: (_) => ref
              .read(actorFavoritesProvider.notifier)
              .isFavorite(widget.person.id),
          orElse: () => false,
        );

    final hasGlobalBackdrop = AmbientBackdropScope.hasAncestor(context);
    final safePadding = MediaQuery.paddingOf(context);
    final headerTopPadding =
        safePadding.top +
        AppChrome.windowControlsHeight +
        PersonWorksPage._headerTopGap;
    final kindCounts = _computeKindCounts();
    final visibleItems = _computeVisibleItems();
    final isFiltered =
        _kindFilter != _PersonWorkKindFilter.all || _onlyUnplayed;

    final scrollContent = SafeArea(
      top: false,
      bottom: false,
      child: PeekSmoothScroll(
        controller: _scrollController,
        child: CustomScrollView(
          key: const PageStorageKey('person-works-scroll'),
          controller: _scrollController,
          scrollCacheExtent: const ScrollCacheExtent.pixels(600),
          slivers: [
            SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: PersonWorksPage._maxContentWidth,
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      PersonWorksPage._horizontalPadding,
                      headerTopPadding,
                      PersonWorksPage._horizontalPadding,
                      22,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _PersonWorksHeader(
                          person: widget.person,
                          total: _totalItemCount,
                          visibleCount: visibleItems.length,
                          loading: _loading,
                          hydratingFilter: _hydratingFilter,
                          hasItems: _items.isNotEmpty,
                          isFiltered: isFiltered,
                          isFavorite: isFav,
                          kindCounts: kindCounts,
                          selectedKind: _kindFilter,
                          onlyUnplayed: _onlyUnplayed,
                          sort: _sort,
                          onSelectKind: _setKindFilter,
                          onToggleUnplayed: _toggleUnplayed,
                          onSelectSort: _setSort,
                          onToggleFavorite: _toggleFavorite,
                        ),
                        const SizedBox(height: 18),
                        Container(
                          height: 1,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.white.withValues(alpha: 0.14),
                                Colors.white.withValues(alpha: 0.05),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (_loading && _items.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null && _items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _PersonWorksMessage(
                  icon: Icons.cloud_off_rounded,
                  title: '暂时无法读取作品',
                  message: _error!,
                  actionLabel: '重新加载',
                  onAction: () => _loadInitial(forceRefresh: true),
                ),
              )
            else if (_items.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _PersonWorksMessage(
                  icon: Icons.movie_filter_rounded,
                  title: '媒体库中暂无相关作品',
                  message: '服务器没有返回这位演员参演的电影、剧集或视频。',
                ),
              )
            else if (visibleItems.isEmpty && _hydratingFilter)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (visibleItems.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _PersonWorksMessage(
                  icon: Icons.filter_alt_off_rounded,
                  title: '没有符合筛选条件的作品',
                  message: '尝试切换作品类型，或关闭“仅看未播”筛选。',
                  actionLabel: '重置筛选',
                  actionKey: const ValueKey('person-works-reset-filter'),
                  onAction: _resetFilters,
                ),
              )
            else
              SliverLayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.crossAxisExtent;
                  final columns = switch (width) {
                    < 520 => 2,
                    < 760 => 3,
                    < 1000 => 4,
                    < 1260 => 5,
                    _ => 6,
                  };
                  return SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      24,
                      0,
                      24,
                      28 + safePadding.bottom,
                    ),
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 24,
                        childAspectRatio: 0.62,
                      ),
                      itemCount: visibleItems.length,
                      itemBuilder: (context, index) {
                        final item = visibleItems[index];
                        return PeekStaggeredGridItem(
                          key: ValueKey(
                            'person-work-stagger-$index-${item.id}',
                          ),
                          index: index,
                          columns: columns,
                          child: _PersonWorkCard(
                            item: item,
                            onOpen: () => widget.onOpen(item),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            if (_items.isNotEmpty &&
                (_loadingMore || _paginationError != null || _hasMore))
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 40),
                  child: Center(
                    child: _loadingMore
                        ? const SizedBox.square(
                            dimension: 28,
                            child: CircularProgressIndicator(strokeWidth: 2.4),
                          )
                        : TextButton.icon(
                            onPressed: _loadMore,
                            icon: Icon(
                              _paginationError == null
                                  ? Icons.expand_more_rounded
                                  : Icons.refresh_rounded,
                            ),
                            label: Text(
                              _paginationError == null ? '加载更多' : '加载失败，点击重试',
                            ),
                          ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    final stagedBody = Stack(
      children: [
        scrollContent,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ValueListenableBuilder<bool>(
            valueListenable: _showScrolledTopBar,
            builder: (context, showGlass, _) => PeekSubpageTopBar(
              title: widget.person.name,
              showGlass: showGlass,
              onBack: () => Navigator.of(context).pop(),
            ),
          ),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: hasGlobalBackdrop
          ? Colors.transparent
          : AppColors.canvas,
      body: hasGlobalBackdrop ? stagedBody : AmbientBackdrop(child: stagedBody),
    );
  }
}

int _compareNullableInt(int? a, int? b) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  return a.compareTo(b);
}

int _compareNullableDouble(double? a, double? b) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  return a.compareTo(b);
}

class _PersonWorksHeader extends StatelessWidget {
  const _PersonWorksHeader({
    required this.person,
    required this.total,
    required this.visibleCount,
    required this.loading,
    required this.hydratingFilter,
    required this.hasItems,
    required this.isFiltered,
    required this.isFavorite,
    required this.kindCounts,
    required this.selectedKind,
    required this.onlyUnplayed,
    required this.sort,
    required this.onSelectKind,
    required this.onToggleUnplayed,
    required this.onSelectSort,
    required this.onToggleFavorite,
  });

  final MediaPerson person;
  final int total;
  final int visibleCount;
  final bool loading;
  final bool hydratingFilter;
  final bool hasItems;
  final bool isFiltered;
  final bool isFavorite;
  final Map<_PersonWorkKindFilter, int> kindCounts;
  final _PersonWorkKindFilter selectedKind;
  final bool onlyUnplayed;
  final _PersonWorkSort sort;
  final ValueChanged<_PersonWorkKindFilter> onSelectKind;
  final VoidCallback onToggleUnplayed;
  final ValueChanged<_PersonWorkSort> onSelectSort;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final avatar = Container(
      width: PersonWorksPage.avatarDimension,
      height: PersonWorksPage.avatarDimension,
      decoration: BoxDecoration(
        borderRadius: AppRadius.borderRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.42),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: AppRadius.borderRadius,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.24),
          width: 1.2,
        ),
      ),
      child: ClipRRect(
        borderRadius: AppRadius.borderRadius,
        child: PeekMediaImage(
          uri: person.imageUri,
          headers: person.imageHeaders,
          kind: PeekMediaImageKind.person,
          memCacheWidth: 280,
          fadeInDuration: Duration.zero,
          fadeOutDuration: Duration.zero,
          placeholderBackground: AppColors.surfaceHigh,
        ),
      ),
    );

    final flying = PeekSharedFlight.flyingOf(context);
    final slottedAvatar = flying == null
        ? avatar
        : ValueListenableBuilder<bool>(
            valueListenable: flying,
            builder: (context, isFlying, child) => Opacity(
              key: const ValueKey('person-header-avatar-slot'),
              opacity: isFlying ? 0.0 : 1.0,
              child: child,
            ),
            child: avatar,
          );

    final countLabel = loading
        ? '正在整理媒体库作品…'
        : isFiltered
        ? '已筛选 $visibleCount / $total 部'
        : '媒体库中共 $total 部相关作品';

    final profileBlock = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        slottedAvatar,
        const SizedBox(width: 20),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'CAST & CREW',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.spotlight,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  person.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.07),
                        borderRadius: AppRadius.borderCapsule,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            countLabel,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (hydratingFilter) ...[
                            const SizedBox(width: 6),
                            const SizedBox.square(
                              dimension: 11,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.8,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    _HeaderFavoriteButton(
                      isFavorite: isFavorite,
                      onPressed: onToggleFavorite,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );

    final filterBar = !loading && hasItems
        ? _WorksFilterBar(
            kindCounts: kindCounts,
            selectedKind: selectedKind,
            onlyUnplayed: onlyUnplayed,
            sort: sort,
            onSelectKind: onSelectKind,
            onToggleUnplayed: onToggleUnplayed,
            onSelectSort: onSelectSort,
          )
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (filterBar == null) {
          return profileBlock;
        }
        if (constraints.maxWidth >= 760) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: profileBlock),
              const SizedBox(width: 20),
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: filterBar,
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [profileBlock, const SizedBox(height: 16), filterBar],
        );
      },
    );
  }
}

class _HeaderFavoriteButton extends StatelessWidget {
  const _HeaderFavoriteButton({
    required this.isFavorite,
    required this.onPressed,
  });

  final bool isFavorite;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final bgColor = isFavorite
        ? AppColors.favoriteRose.withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.08);
    final borderColor = isFavorite
        ? AppColors.favoriteRose.withValues(alpha: 0.45)
        : Colors.white.withValues(alpha: 0.22);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const ValueKey('actor-favorite-button'),
        borderRadius: AppRadius.borderCapsule,
        onTap: onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5.5),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: AppRadius.borderCapsule,
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                size: 15,
                color: isFavorite ? AppColors.favoriteRose : Colors.white,
              ),
              const SizedBox(width: 6),
              Text(
                isFavorite ? '已收藏' : '收藏演员',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isFavorite ? AppColors.favoriteRose : Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorksFilterBar extends StatelessWidget {
  const _WorksFilterBar({
    required this.kindCounts,
    required this.selectedKind,
    required this.onlyUnplayed,
    required this.sort,
    required this.onSelectKind,
    required this.onToggleUnplayed,
    required this.onSelectSort,
  });

  final Map<_PersonWorkKindFilter, int> kindCounts;
  final _PersonWorkKindFilter selectedKind;
  final bool onlyUnplayed;
  final _PersonWorkSort sort;
  final ValueChanged<_PersonWorkKindFilter> onSelectKind;
  final VoidCallback onToggleUnplayed;
  final ValueChanged<_PersonWorkSort> onSelectSort;

  @override
  Widget build(BuildContext context) {
    final availableKinds = <_PersonWorkKindFilter>[
      _PersonWorkKindFilter.all,
      for (final kind in const [
        _PersonWorkKindFilter.movie,
        _PersonWorkKindFilter.series,
        _PersonWorkKindFilter.other,
      ])
        if ((kindCounts[kind] ?? 0) > 0) kind,
    ];
    final showKindTabs = availableKinds.length > 2;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (showKindTabs)
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: AppRadius.borderCapsule,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.16),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final kind in availableKinds)
                  _SegmentedKindChip(
                    key: ValueKey('person-works-kind-${kind.name}'),
                    label: kind == _PersonWorkKindFilter.all
                        ? kind.label
                        : '${kind.label} ${kindCounts[kind]}',
                    selected: selectedKind == kind,
                    onTap: () => onSelectKind(kind),
                  ),
              ],
            ),
          ),
        _UtilityToggleChip(
          key: const ValueKey('person-works-unplayed-filter'),
          icon: onlyUnplayed
              ? Icons.visibility_off_rounded
              : Icons.visibility_off_outlined,
          label: '未播',
          selected: onlyUnplayed,
          onTap: onToggleUnplayed,
        ),
        PopupMenuButton<_PersonWorkSort>(
          key: const ValueKey('person-works-sort-menu'),
          initialValue: sort,
          tooltip: '更改排序方式',
          onSelected: onSelectSort,
          itemBuilder: (context) => [
            for (final option in _PersonWorkSort.values)
              PopupMenuItem(
                value: option,
                child: Row(
                  children: [
                    Icon(
                      option == sort
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 18,
                      color: option == sort
                          ? AppColors.spotlight
                          : AppColors.textTertiary,
                    ),
                    const SizedBox(width: 10),
                    Text(option.label),
                  ],
                ),
              ),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.07),
              borderRadius: AppRadius.borderCapsule,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.18),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.sort_rounded,
                  size: 15,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  sort.label,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SegmentedKindChip extends StatelessWidget {
  const _SegmentedKindChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: AppRadius.borderCapsule,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: selected
                ? Colors.white.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: AppRadius.borderCapsule,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _UtilityToggleChip extends StatelessWidget {
  const _UtilityToggleChip({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bgColor = selected
        ? AppColors.spotlight.withValues(alpha: 0.18)
        : Colors.white.withValues(alpha: 0.07);
    final borderColor = selected
        ? AppColors.spotlight.withValues(alpha: 0.48)
        : Colors.white.withValues(alpha: 0.18);
    final fgColor = selected ? AppColors.spotlight : AppColors.textPrimary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: AppRadius.borderCapsule,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: AppRadius.borderCapsule,
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: fgColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: fgColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PersonWorkCard extends StatelessWidget {
  const _PersonWorkCard({required this.item, required this.onOpen});

  final MediaItem item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return PeekMediaPosterCard(
      item: item,
      inkKey: ValueKey('person-work-${item.id}'),
      semanticLabel: '查看 ${item.name} 详情',
      subtitle: _metadata(item),
      onTap: onOpen,
      topRightOverlay: item.played ? const PeekPlayedBadge() : null,
      artwork: PeekMediaImage(
        uri: item.imageUri,
        headers: item.imageHeaders,
        kind: PeekMediaImageKind.poster,
        memCacheWidth: 320,
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        budgeted: true,
        fit: BoxFit.cover,
        placeholderIcon: _kindIcon(item.kind),
      ),
    );
  }
}

class _PersonWorksMessage extends StatelessWidget {
  const _PersonWorksMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.actionKey,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final Key? actionKey;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 46, color: AppColors.textTertiary),
                const SizedBox(height: 16),
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textTertiary,
                    height: 1.5,
                  ),
                ),
                if (onAction != null && actionLabel != null) ...[
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    key: actionKey,
                    onPressed: onAction,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(actionLabel!),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _metadata(MediaItem item) {
  final parts = <String>[_kindLabel(item.kind)];
  if (item.productionYear != null) parts.add('${item.productionYear}');
  if (item.runTime != null && item.runTime!.inMinutes > 0) {
    parts.add('${item.runTime!.inMinutes} 分钟');
  }
  return parts.join(' · ');
}

String _kindLabel(MediaItemKind kind) => kind.label;

IconData _kindIcon(MediaItemKind kind) {
  return switch (kind) {
    MediaItemKind.movie => Icons.movie_rounded,
    MediaItemKind.series => Icons.live_tv_rounded,
    MediaItemKind.season => Icons.video_library_rounded,
    MediaItemKind.episode => Icons.play_circle_outline_rounded,
    MediaItemKind.video => Icons.ondemand_video_rounded,
    MediaItemKind.audio => Icons.music_note_rounded,
    MediaItemKind.person => Icons.person_outline_rounded,
    MediaItemKind.folder => Icons.folder_rounded,
  };
}
