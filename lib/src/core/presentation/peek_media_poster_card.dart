import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/presentation/peek_3d_card.dart';
import 'package:embyplayer/src/core/presentation/peek_context_menu.dart';
import 'package:flutter/material.dart';

/// Unified "watched/played" circular indicator badge for media posters.
class PeekPlayedBadge extends StatelessWidget {
  const PeekPlayedBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: const BoxDecoration(
        color: AppColors.success,
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.check_rounded, color: AppColors.canvas, size: 18),
    );
  }
}

/// Unified "favorited" circular indicator badge for media posters.
class PeekFavoriteBadge extends StatelessWidget {
  const PeekFavoriteBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: AppColors.canvas.withValues(alpha: 0.84),
        shape: BoxShape.circle,
      ),
      child: const Icon(
        Icons.favorite_rounded,
        color: AppColors.spotlight,
        size: 17,
      ),
    );
  }
}

/// Unified multi-select indicator badge for media posters.
class PeekSelectionBadge extends StatelessWidget {
  const PeekSelectionBadge({super.key, required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: AppMotion.fast,
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: selected ? AppColors.spotlight : Colors.black54,
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? AppColors.spotlightLight : Colors.white70,
          width: 1.5,
        ),
      ),
      child: selected
          ? const Icon(Icons.check_rounded, color: AppColors.canvas, size: 18)
          : null,
    );
  }
}

/// Shared borderless poster card used across Home rails, Library grids,
/// Favorites grids, and Person Works grids.
///
/// Unselected cards remain borderless with no persistent glass stroke, per
/// design system rules. Selected cards highlight with a 2px [AppColors.spotlight]
/// outline.
class PeekMediaPosterCard extends StatelessWidget {
  const PeekMediaPosterCard({
    super.key,
    required this.item,
    required this.artwork,
    required this.semanticLabel,
    required this.subtitle,
    required this.onTap,
    this.cardKey,
    this.inkKey,
    this.onLongPress,
    this.onHover,
    this.contextMenuItems,
    this.selected = false,
    this.progress = 0.0,
    this.topLeftOverlay,
    this.topRightOverlay,
    this.bottomLeftOverlay,
  });

  /// Optional hover-intent prewarm hook registered by the app layer so
  /// core presentation widgets stay decoupled from feature detail pages.
  static void Function(BuildContext context, MediaItem item)? onSchedulePrewarm;

  final MediaItem item;
  final Widget artwork;
  final String semanticLabel;
  final String subtitle;
  final VoidCallback onTap;
  final Key? cardKey;
  final Key? inkKey;
  final VoidCallback? onLongPress;
  final VoidCallback? onHover;
  final List<PeekContextMenuItem> Function(BuildContext context)?
  contextMenuItems;
  final bool selected;
  final double progress;
  final Widget? topLeftOverlay;
  final Widget? topRightOverlay;
  final Widget? bottomLeftOverlay;

  @override
  Widget build(BuildContext context) {
    Widget body = Semantics(
      label: semanticLabel,
      button: true,
      selected: selected ? true : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Peek3DCard(
              onTap: onTap,
              onHoverIntent: () => onSchedulePrewarm?.call(context, item),
              borderRadius: AppRadius.card,
              child: Material(
                key: cardKey,
                color: AppColors.surfaceLow,
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.borderCard,
                  side: selected
                      ? const BorderSide(color: AppColors.spotlight, width: 2)
                      : BorderSide.none,
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: inkKey,
                  borderRadius: AppRadius.borderCard,
                  onTap: onTap,
                  onLongPress: onLongPress,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      artwork,
                      if (topLeftOverlay != null)
                        Positioned(top: 10, left: 10, child: topLeftOverlay!),
                      if (topRightOverlay != null)
                        Positioned(top: 10, right: 10, child: topRightOverlay!),
                      if (bottomLeftOverlay != null)
                        Positioned(
                          left: 10,
                          bottom: 10,
                          child: bottomLeftOverlay!,
                        ),
                      if (progress > 0 && progress < 1)
                        Positioned(
                          left: 8,
                          right: 8,
                          bottom: 8,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 4,
                              backgroundColor: Colors.black54,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          const SizedBox(height: 3),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textTertiary,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );

    if (contextMenuItems != null) {
      body = PeekContextMenuRegion(items: contextMenuItems!, child: body);
    }

    if (onHover != null) {
      body = MouseRegion(onEnter: (_) => onHover!(), child: body);
    }

    return body;
  }
}
