import 'package:embyplayer/src/core/presentation/app_chrome.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class DedupeHeaderBar extends StatelessWidget {
  const DedupeHeaderBar({
    super.key,
    required this.libraryName,
    required this.scanning,
    required this.onBack,
    required this.onRescan,
  });

  final String? libraryName;
  final bool scanning;
  final VoidCallback onBack;
  final VoidCallback onRescan;

  @override
  Widget build(BuildContext context) {
    final rightPadding = defaultTargetPlatform == TargetPlatform.windows
        ? AppChrome.windowControlsWidth + 18.0
        : 28.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(28, 16, rightPadding, 12),
      child: Row(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: AppRadius.borderCapsule,
              hoverColor: Colors.white.withValues(alpha: 0.12),
              onTap: onBack,
              child: Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.18),
                    width: 1.0,
                  ),
                ),
                child: const Icon(
                  Icons.arrow_back_rounded,
                  size: 20,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.spotlight.withValues(alpha: 0.14),
                        borderRadius: AppRadius.borderButton,
                        border: Border.all(
                          color: AppColors.spotlight.withValues(alpha: 0.32),
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_fix_high_rounded,
                            size: 11,
                            color: AppColors.spotlight,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            libraryName != null
                                ? '媒体库 · $libraryName'
                                : '智能存储优化',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                              color: AppColors.spotlight,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  libraryName != null
                      ? '媒体库查重与智能去重 · $libraryName'
                      : '媒体库查重与智能去重',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  '基于 TMDb 元数据、封面海报、同名演职员、片长及识别码，多维聚类识别冗余文件',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          FilledButton.icon(
            onPressed: scanning ? null : onRescan,
            icon: scanning
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('重新扫描'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.12),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: AppRadius.shapeButton,
            ),
          ),
        ],
      ),
    );
  }
}

class DedupeMetricBar extends StatelessWidget {
  const DedupeMetricBar({
    super.key,
    required this.scannedItemCount,
    required this.groupCount,
    required this.formattedSavings,
    required this.selectedDeleteCount,
    required this.formattedSelectedDeleteBytes,
  });

  final int scannedItemCount;
  final int groupCount;
  final String formattedSavings;
  final int selectedDeleteCount;
  final String formattedSelectedDeleteBytes;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 960;
        final card1 = _DedupeMetricCard(
          title: '已扫描条目',
          value: '$scannedItemCount 项',
          icon: Icons.movie_filter_rounded,
          color: AppColors.indigo,
        );
        final card2 = _DedupeMetricCard(
          title: '发现重复组',
          value: '$groupCount 组',
          icon: Icons.difference_rounded,
          color: AppColors.spotlight,
          isHighlighted: groupCount > 0,
        );
        final card3 = _DedupeMetricCard(
          title: '预估可释放空间',
          value: formattedSavings,
          icon: Icons.cleaning_services_rounded,
          color: AppColors.success,
        );
        final card4 = _DedupeMetricCard(
          title: '已选待清理',
          value: '$selectedDeleteCount 项 · $formattedSelectedDeleteBytes',
          icon: Icons.delete_sweep_rounded,
          color: selectedDeleteCount > 0
              ? AppColors.error
              : AppColors.textTertiary,
          isHighlighted: selectedDeleteCount > 0,
        );

        if (isCompact) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(28, 4, 28, 14),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: card1),
                    const SizedBox(width: 14),
                    Expanded(child: card2),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: card3),
                    const SizedBox(width: 14),
                    Expanded(child: card4),
                  ],
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(28, 4, 28, 14),
          child: Row(
            children: [
              Expanded(child: card1),
              const SizedBox(width: 14),
              Expanded(child: card2),
              const SizedBox(width: 14),
              Expanded(child: card3),
              const SizedBox(width: 14),
              Expanded(child: card4),
            ],
          ),
        );
      },
    );
  }
}

class _DedupeMetricCard extends StatelessWidget {
  const _DedupeMetricCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    this.isHighlighted = false,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final bool isHighlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isHighlighted ? 0.12 : 0.08),
        borderRadius: AppRadius.borderCard,
        border: Border.all(
          color: color.withValues(alpha: isHighlighted ? 0.48 : 0.22),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
          if (isHighlighted)
            BoxShadow(
              color: color.withValues(alpha: 0.18),
              blurRadius: 20,
              spreadRadius: 1,
            ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: AppRadius.borderInput,
              border: Border.all(
                color: color.withValues(alpha: 0.35),
                width: 1.0,
              ),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                    color: AppColors.textTertiary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cascadia Mono',
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DedupeToolbar extends StatelessWidget {
  const DedupeToolbar({
    super.key,
    required this.selectedFilter,
    required this.onSelectFilter,
    required this.selectedDeleteCount,
    required this.scanning,
    required this.hasGroups,
    required this.onClearSelection,
    required this.onPreselectRecommended,
    required this.onBatchDelete,
  });

  final String selectedFilter;
  final ValueChanged<String> onSelectFilter;
  final int selectedDeleteCount;
  final bool scanning;
  final bool hasGroups;
  final VoidCallback onClearSelection;
  final VoidCallback onPreselectRecommended;
  final VoidCallback onBatchDelete;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 860;

        final filterSegment = Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: AppRadius.borderInput,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.12),
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _DedupeFilterChip(
                label: '全部类型',
                icon: Icons.apps_rounded,
                selected: selectedFilter == 'all',
                onTap: () => onSelectFilter('all'),
              ),
              const SizedBox(width: 4),
              _DedupeFilterChip(
                label: '电影',
                icon: Icons.movie_rounded,
                selected: selectedFilter == 'movie',
                onTap: () => onSelectFilter('movie'),
              ),
              const SizedBox(width: 4),
              _DedupeFilterChip(
                label: '剧集/单集',
                icon: Icons.tv_rounded,
                selected: selectedFilter == 'series',
                onTap: () => onSelectFilter('series'),
              ),
              const SizedBox(width: 4),
              _DedupeFilterChip(
                label: '本地文件',
                icon: Icons.folder_open_rounded,
                selected: selectedFilter == 'local',
                onTap: () => onSelectFilter('local'),
              ),
            ],
          ),
        );

        final actionButtons = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selectedDeleteCount > 0) ...[
              TextButton.icon(
                onPressed: onClearSelection,
                icon: const Icon(Icons.close_rounded, size: 14),
                label: Text('取消全选 ($selectedDeleteCount)'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
            ],
            OutlinedButton.icon(
              key: const ValueKey('dedupe-smart-preselect-btn'),
              onPressed: scanning || !hasGroups ? null : onPreselectRecommended,
              icon: const Icon(Icons.auto_awesome_rounded, size: 16),
              label: const Text('一键预选冗余'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                side: BorderSide(
                  color: Colors.white.withValues(alpha: 0.24),
                  width: 1.0,
                ),
                shape: AppRadius.shapeButton,
              ),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              key: const ValueKey('dedupe-batch-delete-btn'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                shape: AppRadius.shapeButton,
              ),
              onPressed: scanning || selectedDeleteCount == 0
                  ? null
                  : onBatchDelete,
              icon: const Icon(Icons.delete_sweep_rounded, size: 16),
              label: Text('批量清理 ($selectedDeleteCount 项)'),
            ),
          ],
        );

        if (isNarrow) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: filterSegment,
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: actionButtons,
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 14),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: filterSegment,
                ),
              ),
              const SizedBox(width: 16),
              actionButtons,
            ],
          ),
        );
      },
    );
  }
}

class _DedupeFilterChip extends StatelessWidget {
  const _DedupeFilterChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: AppRadius.borderButton,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.spotlight.withValues(alpha: 0.22)
                : Colors.transparent,
            borderRadius: AppRadius.borderButton,
            border: Border.all(
              color: selected
                  ? AppColors.spotlight.withValues(alpha: 0.44)
                  : Colors.transparent,
              width: 1.0,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppColors.spotlight.withValues(alpha: 0.20),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: selected ? AppColors.spotlight : AppColors.textTertiary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? Colors.white : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DedupeFloatingActionBar extends StatelessWidget {
  const DedupeFloatingActionBar({
    super.key,
    required this.selectedDeleteCount,
    required this.formattedSelectedDeleteBytes,
    required this.onClearSelection,
    required this.onBatchDelete,
  });

  final int selectedDeleteCount;
  final String formattedSelectedDeleteBytes;
  final VoidCallback onClearSelection;
  final VoidCallback onBatchDelete;

  @override
  Widget build(BuildContext context) {
    final hasSelection = selectedDeleteCount > 0;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 24,
      child: Center(
        child: AnimatedSwitcher(
          duration: AppMotion.standard,
          reverseDuration: AppMotion.fast,
          switchInCurve: AppMotion.enterCurve,
          switchOutCurve: AppMotion.exitCurve,
          transitionBuilder: (child, animation) {
            return SlideTransition(
              position:
                  Tween<Offset>(
                    begin: const Offset(0.0, 1.4),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: AppMotion.enterCurve,
                      reverseCurve: AppMotion.exitCurve,
                    ),
                  ),
              child: FadeTransition(
                opacity: CurvedAnimation(
                  parent: animation,
                  curve: AppMotion.enterCurve,
                  reverseCurve: AppMotion.exitCurve,
                ),
                child: child,
              ),
            );
          },
          child: hasSelection
              ? KeyedSubtree(
                  key: const ValueKey('dedupe-floating-island-container'),
                  child: VisionGlassCapsuleIsland(
                    margin: EdgeInsets.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppColors.error.withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.delete_sweep_rounded,
                            color: AppColors.error,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text.rich(
                          TextSpan(
                            text: '已选 ',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                            children: [
                              TextSpan(
                                text: '$selectedDeleteCount',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  fontFamily: 'Cascadia Mono',
                                ),
                              ),
                              const TextSpan(text: ' 项 · 预计释放 '),
                              TextSpan(
                                text: formattedSelectedDeleteBytes,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.success,
                                  fontFamily: 'Cascadia Mono',
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        TextButton(
                          onPressed: onClearSelection,
                          child: const Text('取消全选'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          key: const ValueKey(
                            'dedupe-floating-batch-delete-btn',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.error,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            shape: AppRadius.shapeButton,
                          ),
                          onPressed: onBatchDelete,
                          icon: const Icon(
                            Icons.delete_sweep_rounded,
                            size: 16,
                          ),
                          label: const Text('立即批量清理'),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox.shrink(
                  key: ValueKey('dedupe-floating-island-idle'),
                ),
        ),
      ),
    );
  }
}

class DedupeEmptyState extends StatelessWidget {
  const DedupeEmptyState({
    super.key,
    required this.scannedItemCount,
    required this.scanning,
    required this.onBack,
    required this.onRescan,
  });

  final int scannedItemCount;
  final bool scanning;
  final VoidCallback onBack;
  final VoidCallback onRescan;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
          padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 32),
          constraints: const BoxConstraints(maxWidth: 520),
          decoration: AppGlass.visionOSDecoration(
            radius: AppRadius.stage,
            elevated: true,
            glowColor: AppColors.success.withValues(alpha: 0.12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.success.withValues(alpha: 0.14),
                  border: Border.all(
                    color: AppColors.success.withValues(alpha: 0.36),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.verified_rounded,
                  color: AppColors.success,
                  size: 44,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                '太棒了！媒体库未发现任何冗余重复内容',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                scannedItemCount > 0
                    ? '已对 $scannedItemCount 个媒体文件执行多维特征识别（比对 TMDb 元数据、封面指纹、演职员与规格特征），当前分类下未检测到冗余拷贝。'
                    : '当前分类下没有相同 TMDb ID 或同名上映年份的重复媒体。',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: AppColors.textTertiary,
                ),
              ),
              const SizedBox(height: 22),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back_rounded, size: 16),
                    label: const Text('返回媒体库'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.22),
                        width: 1.0,
                      ),
                      shape: AppRadius.shapeButton,
                    ),
                  ),
                  const SizedBox(width: 14),
                  FilledButton.icon(
                    onPressed: scanning ? null : onRescan,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('重新检测'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      shape: AppRadius.shapeButton,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
