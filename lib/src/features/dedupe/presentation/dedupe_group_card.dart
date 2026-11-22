import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_3d_card.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:embyplayer/src/features/dedupe/domain/duplicate_media_group.dart';
import 'package:flutter/material.dart';

class DedupeGroupCard extends StatelessWidget {
  const DedupeGroupCard({
    super.key,
    required this.group,
    required this.onIgnoreGroup,
    required this.onOpenDetail,
    required this.onPreviewPlayback,
    required this.onToggleDeleteSelection,
    required this.onDeleteItem,
  });

  final DuplicateMediaGroup group;
  final VoidCallback onIgnoreGroup;
  final ValueChanged<MediaItem> onOpenDetail;
  final ValueChanged<MediaItem> onPreviewPlayback;
  final ValueChanged<String> onToggleDeleteSelection;
  final ValueChanged<MediaItem> onDeleteItem;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppGlass.decoration(radius: AppRadius.card, elevated: true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.spotlight.withValues(alpha: 0.16),
                  borderRadius: AppRadius.borderButton,
                ),
                child: const Icon(
                  Icons.copy_all_rounded,
                  size: 18,
                  color: AppColors.spotlight,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  group.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (group.productionYear != null) ...[
                const SizedBox(width: 6),
                Text(
                  '(${group.productionYear})',
                  style: const TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 14,
                  ),
                ),
              ],
              const SizedBox(width: 12),
              VisionGlassBadge(
                label: group.matchDetail,
                icon: Icons.verified_rounded,
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: onIgnoreGroup,
                icon: const Icon(Icons.remove_circle_outline_rounded, size: 15),
                label: const Text('忽略此组', style: TextStyle(fontSize: 12.5)),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, cardConstraints) {
              final width = cardConstraints.maxWidth;
              final int columns = width >= 1280 ? 3 : (width >= 740 ? 2 : 1);
              const double spacing = 16.0;
              final double itemWidth =
                  (width - (columns - 1) * spacing) / columns;

              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final groupItem in group.items)
                    SizedBox(
                      width: itemWidth,
                      child: DedupeItemComparisonCard(
                        group: group,
                        groupItem: groupItem,
                        onOpenDetail: () => onOpenDetail(groupItem.item),
                        onPreviewPlayback: () =>
                            onPreviewPlayback(groupItem.item),
                        onToggleDeleteSelection: () =>
                            onToggleDeleteSelection(groupItem.item.id),
                        onDeleteItem: () => onDeleteItem(groupItem.item),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class DedupeItemComparisonCard extends StatelessWidget {
  const DedupeItemComparisonCard({
    super.key,
    required this.group,
    required this.groupItem,
    required this.onOpenDetail,
    required this.onPreviewPlayback,
    required this.onToggleDeleteSelection,
    required this.onDeleteItem,
  });

  final DuplicateMediaGroup group;
  final DuplicateGroupItem groupItem;
  final VoidCallback onOpenDetail;
  final VoidCallback onPreviewPlayback;
  final VoidCallback onToggleDeleteSelection;
  final VoidCallback onDeleteItem;

  @override
  Widget build(BuildContext context) {
    final item = groupItem.item;
    final metrics = groupItem.metrics;
    final isKeep = groupItem.isRecommendedKeep;
    final isSelectedDelete = group.selectedDeleteIds.contains(item.id);

    final bestGroupItem = group.items.firstWhere(
      (it) => it.isRecommendedKeep,
      orElse: () => group.items.first,
    );
    final scoreDiff = bestGroupItem.metrics.qualityScore - metrics.qualityScore;

    final borderColor = isKeep
        ? AppColors.success.withValues(alpha: 0.45)
        : (isSelectedDelete
              ? AppColors.error.withValues(alpha: 0.50)
              : Colors.white.withValues(alpha: 0.12));

    final bgColor = isKeep
        ? AppColors.success.withValues(alpha: 0.08)
        : (isSelectedDelete
              ? AppColors.error.withValues(alpha: 0.08)
              : Colors.white.withValues(alpha: 0.04));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: AppRadius.borderCard,
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: [
          if (isSelectedDelete)
            BoxShadow(
              color: AppColors.error.withValues(alpha: 0.16),
              blurRadius: 16,
            )
          else if (isKeep)
            BoxShadow(
              color: AppColors.success.withValues(alpha: 0.12),
              blurRadius: 16,
            ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76,
            height: 114,
            child: Peek3DCard(
              onTap: onOpenDetail,
              child: ClipRRect(
                borderRadius: AppRadius.borderButton,
                child: PeekMediaImage(
                  uri: item.imageUri,
                  headers: item.imageHeaders,
                  kind: PeekMediaImageKind.poster,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (isKeep)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: const BoxDecoration(
                          color: AppColors.success,
                          borderRadius: AppRadius.borderButton,
                        ),
                        child: const Text(
                          '推荐保留 (优质)',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.black,
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.error.withValues(alpha: 0.18),
                          borderRadius: AppRadius.borderButton,
                          border: Border.all(
                            color: AppColors.error.withValues(alpha: 0.4),
                            width: 0.8,
                          ),
                        ),
                        child: const Text(
                          '冗余拷贝',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AppColors.error,
                          ),
                        ),
                      ),
                    const Spacer(),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '综合评分: ${metrics.qualityScore}',
                          style: const TextStyle(
                            fontFamily: 'Cascadia Mono',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if (!isKeep && scoreDiff > 0)
                          Text(
                            '比保留版本低 $scoreDiff 分',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.orangeAccent,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    VisionGlassBadge(
                      label: metrics.resolutionLabel,
                      icon: Icons.hd_rounded,
                    ),
                    VisionGlassBadge(
                      label: metrics.videoCodec,
                      icon: Icons.video_file_rounded,
                    ),
                    VisionGlassBadge(
                      label: metrics.formattedFileSize,
                      icon: Icons.storage_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (metrics.advantageTags.isNotEmpty)
                  Text(
                    '亮点: ${metrics.advantageTags.join(" · ")}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        minimumSize: const Size(0, 30),
                        shape: AppRadius.shapeButton,
                      ),
                      onPressed: onPreviewPlayback,
                      icon: const Icon(Icons.play_arrow_rounded, size: 15),
                      label: const Text('试播对比', style: TextStyle(fontSize: 11)),
                    ),
                    const Spacer(),
                    if (!isKeep) ...[
                      InkWell(
                        borderRadius: AppRadius.borderButton,
                        onTap: onToggleDeleteSelection,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Checkbox(
                              value: isSelectedDelete,
                              activeColor: AppColors.error,
                              onChanged: (_) => onToggleDeleteSelection(),
                            ),
                            const Text('标记', style: TextStyle(fontSize: 11)),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.error.withValues(
                            alpha: 0.85,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          minimumSize: const Size(0, 30),
                          shape: AppRadius.shapeButton,
                        ),
                        onPressed: onDeleteItem,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 13,
                        ),
                        label: const Text(
                          '清理删除',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
