import 'package:embyplayer/src/core/domain/local_media_library.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_context_menu.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:embyplayer/src/core/presentation/peek_media_poster_card.dart';
import 'package:embyplayer/src/features/player/presentation/global_playback_coordinator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

bool sameLocalLibraries(
  List<LocalMediaLibrary> left,
  List<LocalMediaLibrary> right,
) {
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index].id != right[index].id ||
        left[index].path != right[index].path) {
      return false;
    }
  }
  return true;
}

IconData mediaKindIcon(MediaItemKind kind) {
  return switch (kind) {
    MediaItemKind.movie => Icons.movie_rounded,
    MediaItemKind.series => Icons.live_tv_rounded,
    MediaItemKind.season => Icons.video_collection_rounded,
    MediaItemKind.episode => Icons.play_circle_outline_rounded,
    MediaItemKind.video => Icons.videocam_rounded,
    MediaItemKind.audio => Icons.album_rounded,
    MediaItemKind.person => Icons.person_outline_rounded,
    MediaItemKind.folder => Icons.folder_rounded,
  };
}

class LibraryMediaCard extends ConsumerWidget {
  const LibraryMediaCard({
    super.key,
    required this.item,
    required this.selectionMode,
    required this.selected,
    required this.onOpen,
    required this.onToggleSelection,
    required this.onEnterSelection,
    this.onDelete,
  });

  final MediaItem item;
  final bool selectionMode;
  final bool selected;
  final VoidCallback onOpen;
  final VoidCallback onToggleSelection;
  final VoidCallback? onEnterSelection;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final livePos = ref.watch(
      globalPlaybackCoordinatorProvider.select((s) => s.positionFor(item.id)),
    );
    final effectivePos = (livePos != null && livePos > Duration.zero)
        ? livePos
        : item.resumePosition;
    final progress = item.runTime == null || item.runTime == Duration.zero
        ? 0.0
        : (effectivePos.inMilliseconds / item.runTime!.inMilliseconds).clamp(
            0.0,
            1.0,
          );
    final browsable =
        item.kind == MediaItemKind.folder ||
        item.kind == MediaItemKind.series ||
        item.kind == MediaItemKind.season;
    return PeekMediaPosterCard(
      item: item,
      cardKey: ValueKey('media-card-artwork-${item.id}'),
      semanticLabel: '${item.name}，${item.kind.label}',
      subtitle: _metadata(item),
      selected: selected,
      progress: progress,
      onTap: selectionMode ? onToggleSelection : onOpen,
      onLongPress: selectionMode ? onToggleSelection : onEnterSelection,
      topLeftOverlay: selectionMode
          ? PeekSelectionBadge(selected: selected)
          : (item.favorite ? const PeekFavoriteBadge() : null),
      topRightOverlay: item.played ? const PeekPlayedBadge() : null,
      bottomLeftOverlay: browsable ? const _BrowseBadge() : null,
      artwork: _MediaArtwork(item: item),
      contextMenuItems: (context) => [
        PeekContextMenuItem(
          id: 'open',
          label: browsable ? '打开目录' : '查看详情',
          icon: browsable
              ? Icons.folder_open_rounded
              : Icons.info_outline_rounded,
          onTap: onOpen,
        ),
        if (onEnterSelection != null)
          PeekContextMenuItem(
            id: 'select',
            label: '多选管理',
            icon: Icons.checklist_rounded,
            onTap: onEnterSelection,
          ),
        if (onDelete != null)
          PeekContextMenuItem(
            id: 'delete',
            label: '从服务器/本地删除',
            icon: Icons.delete_outline_rounded,
            danger: true,
            onTap: onDelete,
          ),
      ],
    );
  }

  String _metadata(MediaItem item) {
    final parts = <String>[item.kind.label];
    if (item.productionYear != null) parts.add('${item.productionYear}');
    if (item.runTime != null && item.runTime!.inMinutes > 0) {
      parts.add('${item.runTime!.inMinutes} 分钟');
    }
    return parts.join(' · ');
  }
}

class _BrowseBadge extends StatelessWidget {
  const _BrowseBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: const BoxDecoration(
        color: Colors.black54,
        borderRadius: AppRadius.borderCapsule,
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('进入', style: TextStyle(fontSize: 10)),
          SizedBox(width: 3),
          Icon(Icons.arrow_forward_rounded, size: 13),
        ],
      ),
    );
  }
}

class _MediaArtwork extends StatelessWidget {
  const _MediaArtwork({required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    return PeekMediaImage(
      uri: item.imageUri,
      headers: item.imageHeaders,
      kind: PeekMediaImageKind.poster,
      memCacheWidth: 320,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      budgeted: true,
      fit: BoxFit.cover,
      placeholderIcon: mediaKindIcon(item.kind),
    );
  }
}

class LibraryInlineError extends StatelessWidget {
  const LibraryInlineError({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: AppRadius.borderInput,
        boxShadow: [
          BoxShadow(
            color: AppColors.error.withValues(alpha: 0.12),
            blurRadius: 20,
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.error),
          const SizedBox(width: 12),
          Expanded(child: Text(message)),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

class LibraryPaginationFooter extends StatelessWidget {
  const LibraryPaginationFooter({
    super.key,
    required this.loadedCount,
    required this.totalCount,
    required this.hasMore,
    required this.loading,
    required this.error,
    required this.onLoadMore,
  });

  final int loadedCount;
  final int totalCount;
  final bool hasMore;
  final bool loading;
  final String? error;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Center(
        child: AnimatedSwitcher(
          duration: AppMotion.fast,
          child: loading
              ? const Row(
                  key: ValueKey('loading-more'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 10),
                    Text('正在加载更多…'),
                  ],
                )
              : error != null
              ? Row(
                  key: const ValueKey('load-more-error'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        error!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ),
                    const SizedBox(width: 10),
                    TextButton(onPressed: onLoadMore, child: const Text('重试')),
                  ],
                )
              : hasMore
              ? OutlinedButton.icon(
                  key: const ValueKey('load-more'),
                  onPressed: onLoadMore,
                  icon: const Icon(Icons.expand_more_rounded),
                  label: Text('加载更多（$loadedCount / $totalCount）'),
                )
              : Container(
                  key: const ValueKey('all-loaded'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 8,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceLow,
                    borderRadius: AppRadius.borderCapsule,
                  ),
                  child: Text(
                    '已加载全部 $loadedCount 项',
                    style: const TextStyle(
                      color: AppColors.textTertiary,
                      fontSize: 11,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class LoadingLibraryView extends StatelessWidget {
  const LoadingLibraryView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 18),
          Text('正在从服务器读取媒体库…'),
        ],
      ),
    );
  }
}

class ItemsLoadingGrid extends StatelessWidget {
  const ItemsLoadingGrid({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 220,
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class EmptyLibraryView extends StatelessWidget {
  const EmptyLibraryView({
    super.key,
    this.filtered = false,
    this.onClearFilters,
  });

  final bool filtered;
  final VoidCallback? onClearFilters;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 220),
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(
        color: AppColors.surfaceLow,
        borderRadius: AppRadius.borderCard,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            filtered ? Icons.filter_alt_off_rounded : Icons.inbox_rounded,
            size: 34,
            color: AppColors.textTertiary,
          ),
          const SizedBox(height: 12),
          Text(
            filtered ? '没有符合当前筛选条件的内容' : '这个媒体库暂时没有可显示的内容',
            textAlign: TextAlign.center,
          ),
          if (filtered && onClearFilters != null) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onClearFilters,
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('清除筛选'),
            ),
          ],
        ],
      ),
    );
  }
}

class LibraryMessageView extends StatelessWidget {
  const LibraryMessageView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.embedded = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback? onAction;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      width: 540,
      padding: const EdgeInsets.all(36),
      decoration: AppGlass.decoration(radius: AppRadius.stage, elevated: true),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 42, color: AppColors.spotlight),
          const SizedBox(height: 20),
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (onAction != null) ...[
            const SizedBox(height: 22),
            OutlinedButton.icon(
              onPressed: onAction,
              icon: Icon(
                actionLabel.contains('添加')
                    ? Icons.create_new_folder_rounded
                    : Icons.refresh_rounded,
              ),
              label: Text(actionLabel),
            ),
          ],
        ],
      ),
    );
    if (embedded) return Center(child: content);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: content,
      ),
    );
  }
}
