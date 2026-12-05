import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/media_library_filters.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_horizontal_rail.dart';
import 'package:embyplayer/src/core/presentation/peek_keycap_badge.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:embyplayer/src/core/presentation/peek_page_header.dart';
import 'package:flutter/material.dart';

enum MediaGridDensity { spacious, standard, compact }

class LibraryFilters {
  const LibraryFilters({
    required this.kind,
    required this.status,
    this.resolution = MediaResolutionFilter.all,
    this.minCommunityRating,
    required this.productionYear,
    this.collapseBoxSets = false,
    this.tag,
  });

  final MediaLibraryKindFilter kind;
  final MediaLibraryStatusFilter status;
  final MediaResolutionFilter resolution;
  final double? minCommunityRating;
  final int? productionYear;
  final bool collapseBoxSets;
  final String? tag;
}

class LibraryHeader extends StatelessWidget {
  const LibraryHeader({
    super.key,
    required this.account,
    required this.localLibraryCount,
    required this.onRefresh,
  });

  final AuthenticatedServer? account;
  final int localLibraryCount;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return PeekPageHeader(
      eyebrow: 'MEDIA SHELVES',
      title: account == null ? '你的本地放映架' : '${account!.server.name} 媒体库',
      subtitle: account == null
          ? '已连接 $localLibraryCount 个本地文件夹'
          : '正在浏览 ${account!.server.name} · '
                '${account!.server.kind.label} ${account!.server.version}'
                '${localLibraryCount == 0 ? '' : '，以及 $localLibraryCount 个本地文件夹'}',
      leadingIcon: Icons.video_library_rounded,
      trailing: IconButton.filledTonal(
        tooltip: '刷新媒体库',
        onPressed: onRefresh,
        icon: const Icon(Icons.refresh_rounded),
      ),
    );
  }
}

class LibrarySectionLabel extends StatelessWidget {
  const LibrarySectionLabel({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.detail,
  });

  final String eyebrow;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(eyebrow, style: Theme.of(context).textTheme.labelSmall),
              const SizedBox(height: 6),
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
            ],
          ),
        ),
        Text(
          detail,
          style: const TextStyle(color: AppColors.textTertiary, fontSize: 12),
        ),
      ],
    );
  }
}

class LibraryToolbar extends StatelessWidget {
  const LibraryToolbar({
    super.key,
    required this.sort,
    required this.density,
    required this.activeFilterCount,
    required this.onSortChanged,
    required this.onFilterPressed,
    required this.onDensityChanged,
    required this.onSelectPressed,
    required this.onDedupePressed,
  });

  final MediaLibrarySort sort;
  final MediaGridDensity density;
  final int activeFilterCount;
  final ValueChanged<MediaLibrarySort> onSortChanged;
  final VoidCallback onFilterPressed;
  final ValueChanged<MediaGridDensity> onDensityChanged;
  final VoidCallback? onSelectPressed;
  final VoidCallback onDedupePressed;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        PopupMenuButton<MediaLibrarySort>(
          key: const ValueKey('library-sort-menu'),
          initialValue: sort,
          tooltip: '更改排序方式',
          onSelected: onSortChanged,
          itemBuilder: (context) => [
            for (final option in MediaLibrarySort.values)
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
          child: _ToolbarControl(
            icon: Icons.sort_rounded,
            label: '排序：${sort.label}',
          ),
        ),
        Semantics(
          button: true,
          label: activeFilterCount == 0
              ? '筛选媒体'
              : '筛选媒体，已启用 $activeFilterCount 项',
          child: _ToolbarAction(
            key: const ValueKey('library-filter-button'),
            icon: Icons.tune_rounded,
            label: activeFilterCount == 0 ? '筛选' : '筛选 · $activeFilterCount',
            selected: activeFilterCount > 0,
            onPressed: onFilterPressed,
          ),
        ),
        _DensityControl(value: density, onChanged: onDensityChanged),
        _ToolbarAction(
          key: const ValueKey('library-dedupe-button'),
          icon: Icons.difference_rounded,
          label: '查重',
          onPressed: onDedupePressed,
        ),
        if (onSelectPressed != null)
          _ToolbarAction(
            key: const ValueKey('library-select-button'),
            icon: Icons.checklist_rounded,
            label: '选择',
            onPressed: onSelectPressed!,
          ),
      ],
    );
  }
}

class _ToolbarControl extends StatelessWidget {
  const _ToolbarControl({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: AppGlass.decoration(radius: AppRadius.button),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 19),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontSize: 12)),
          const SizedBox(width: 5),
          const Icon(Icons.expand_more_rounded, size: 17),
        ],
      ),
    );
  }
}

class _ToolbarAction extends StatelessWidget {
  const _ToolbarAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return _LiquidGlassPillButton(
      icon: icon,
      label: label,
      onPressed: onPressed,
      selected: selected,
      minHeight: 44,
      radius: AppRadius.button,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    );
  }
}

class _DensityControl extends StatelessWidget {
  const _DensityControl({required this.value, required this.onChanged});

  final MediaGridDensity value;
  final ValueChanged<MediaGridDensity> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('library-density-control'),
      padding: const EdgeInsets.all(3),
      decoration: AppGlass.decoration(radius: AppRadius.input),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _DensityButton(
            tooltip: '宽松视图',
            icon: Icons.grid_view_rounded,
            selected: value == MediaGridDensity.spacious,
            onPressed: () => onChanged(MediaGridDensity.spacious),
          ),
          _DensityButton(
            tooltip: '标准视图',
            icon: Icons.apps_rounded,
            selected: value == MediaGridDensity.standard,
            onPressed: () => onChanged(MediaGridDensity.standard),
          ),
          _DensityButton(
            tooltip: '紧凑视图',
            icon: Icons.view_comfy_alt_rounded,
            selected: value == MediaGridDensity.compact,
            onPressed: () => onChanged(MediaGridDensity.compact),
          ),
        ],
      ),
    );
  }
}

class _DensityButton extends StatelessWidget {
  const _DensityButton({
    required this.tooltip,
    required this.icon,
    required this.selected,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: tooltip,
      child: PeekKeycapTooltip(
        message: tooltip,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.spotlight.withValues(alpha: 0.22)
                : Colors.transparent,
            borderRadius: AppRadius.borderButton,
            border: Border.all(
              color: selected
                  ? AppColors.spotlight.withValues(alpha: 0.55)
                  : Colors.transparent,
              width: 1.1,
            ),
          ),
          child: IconButton(
            onPressed: onPressed,
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(
              minimumSize: const Size.square(38),
              backgroundColor: Colors.transparent,
              foregroundColor: selected
                  ? AppColors.spotlight
                  : AppColors.textSecondary,
            ),
            icon: Icon(icon, size: 19),
          ),
        ),
      ),
    );
  }
}

class LibraryBulkActionBar extends StatelessWidget {
  const LibraryBulkActionBar({
    super.key,
    required this.selectedCount,
    required this.allLoadedSelected,
    required this.busyLabel,
    required this.favoriteTarget,
    required this.playedTarget,
    required this.showUserStates,
    this.active = true,
    required this.onSelectAll,
    required this.onFavorite,
    required this.onPlayed,
    required this.onDelete,
    required this.onPlayQueue,
    required this.onClose,
  });

  final int selectedCount;
  final bool allLoadedSelected;
  final String? busyLabel;
  final bool favoriteTarget;
  final bool playedTarget;
  final bool showUserStates;
  final bool active;
  final VoidCallback onSelectAll;
  final VoidCallback onFavorite;
  final VoidCallback onPlayed;
  final VoidCallback onDelete;
  final VoidCallback onPlayQueue;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final busy = busyLabel != null;
    final hasSelection = selectedCount > 0 && !busy;
    return Material(
      type: MaterialType.transparency,
      child: VisionGlassCapsuleIsland(
        margin: EdgeInsets.zero,
        radius: AppRadius.capsule,
        blur: AppGlass.blurImmersive,
        enableBlur: active,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.spotlight.withValues(alpha: 0.14),
                borderRadius: AppRadius.borderCapsule,
                border: Border.all(
                  color: AppColors.spotlight.withValues(alpha: 0.34),
                  width: 1.0,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (busy)
                    const SizedBox.square(
                      dimension: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: AppColors.spotlight,
                    ),
                  const SizedBox(width: 7),
                  Text(
                    busy ? '$busyLabel…' : '已选择 $selectedCount 项',
                    style: AppTextStyles.tabular(
                      const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _LiquidGlassPillButton(
              icon: Icons.select_all_rounded,
              label: '全选已加载',
              subtle: true,
              onPressed: busy || allLoadedSelected ? null : onSelectAll,
            ),
            const _GlassHairlineDivider(),
            _LiquidGlassPillButton(
              key: const ValueKey('bulk-play-queue-button'),
              icon: Icons.playlist_play_rounded,
              label: '连续播放',
              selected: hasSelection,
              onPressed: hasSelection ? onPlayQueue : null,
            ),
            if (showUserStates) ...[
              _LiquidGlassPillButton(
                key: const ValueKey('bulk-favorite-button'),
                icon: favoriteTarget
                    ? Icons.favorite_border_rounded
                    : Icons.heart_broken_rounded,
                label: favoriteTarget ? '收藏' : '取消收藏',
                onPressed: hasSelection ? onFavorite : null,
              ),
              _LiquidGlassPillButton(
                key: const ValueKey('bulk-played-button'),
                icon: playedTarget
                    ? Icons.done_all_rounded
                    : Icons.remove_done_rounded,
                label: playedTarget ? '标为已观看' : '标为未观看',
                onPressed: hasSelection ? onPlayed : null,
              ),
            ],
            _LiquidGlassPillButton(
              key: const ValueKey('bulk-delete-button'),
              icon: Icons.delete_outline_rounded,
              label: '批量删除',
              destructive: true,
              onPressed: hasSelection ? onDelete : null,
            ),
            const _GlassHairlineDivider(),
            _LiquidGlassCircleCloseButton(
              tooltip: '退出批量选择',
              onPressed: busy ? null : onClose,
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassHairlineDivider extends StatelessWidget {
  const _GlassHairlineDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 22,
      color: Colors.white.withValues(alpha: 0.14),
    );
  }
}

class _LiquidGlassPillButton extends StatefulWidget {
  const _LiquidGlassPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.subtle = false,
    this.destructive = false,
    this.minHeight = 36,
    this.radius = AppRadius.capsule,
    this.padding = const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool selected;
  final bool subtle;
  final bool destructive;
  final double minHeight;
  final double radius;
  final EdgeInsetsGeometry padding;

  @override
  State<_LiquidGlassPillButton> createState() => _LiquidGlassPillButtonState();
}

class _LiquidGlassPillButtonState extends State<_LiquidGlassPillButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final borderRadius = BorderRadius.circular(widget.radius);
    final Color? accent = widget.destructive
        ? AppColors.error
        : (widget.selected ? AppColors.spotlight : null);
    final Color foreground = widget.destructive
        ? AppColors.error
        : (widget.selected ? AppColors.spotlightLight : AppColors.textPrimary);
    final Color baseTint;
    if (widget.destructive) {
      baseTint = AppColors.error.withValues(alpha: _hovered ? 0.20 : 0.12);
    } else if (widget.selected) {
      baseTint = AppColors.spotlight.withValues(alpha: _hovered ? 0.24 : 0.16);
    } else if (widget.subtle) {
      baseTint = Colors.white.withValues(alpha: _hovered ? 0.10 : 0.04);
    } else {
      baseTint = Colors.white.withValues(alpha: _hovered ? 0.14 : 0.07);
    }
    final rimIntensity = !enabled
        ? 0.35
        : (widget.selected || _hovered ? 0.95 : (widget.subtle ? 0.55 : 0.78));

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: MouseRegion(
        onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: AnimatedOpacity(
          duration: AppMotion.fast,
          opacity: enabled ? 1.0 : 0.42,
          child: AnimatedScale(
            scale: _pressed && enabled ? 0.97 : 1.0,
            duration: AppMotion.fast,
            curve: AppMotion.enterCurve,
            child: ClipRRect(
              borderRadius: borderRadius,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: borderRadius,
                        gradient: AppGlass.liquidMeniscusGradient(
                          tint: baseTint,
                          selected: widget.selected,
                          intensity: widget.subtle ? 0.55 : 0.85,
                        ),
                      ),
                    ),
                  ),
                  Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: widget.onPressed,
                      onHighlightChanged: (active) {
                        if (mounted) setState(() => _pressed = active);
                      },
                      borderRadius: borderRadius,
                      splashColor: (accent ?? Colors.white).withValues(
                        alpha: 0.14,
                      ),
                      highlightColor: Colors.transparent,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: widget.minHeight,
                        ),
                        child: Padding(
                          padding: widget.padding,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(widget.icon, size: 17, color: foreground),
                              const SizedBox(width: 6),
                              Text(
                                widget.label,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: widget.selected
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: foreground,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: LiquidGlassRim(
                      borderRadius: borderRadius,
                      intensity: rimIntensity,
                      accentColor: accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LiquidGlassCircleCloseButton extends StatefulWidget {
  const _LiquidGlassCircleCloseButton({
    required this.tooltip,
    required this.onPressed,
  });

  final String tooltip;
  final VoidCallback? onPressed;

  @override
  State<_LiquidGlassCircleCloseButton> createState() =>
      _LiquidGlassCircleCloseButtonState();
}

class _LiquidGlassCircleCloseButtonState
    extends State<_LiquidGlassCircleCloseButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final borderRadius = AppRadius.borderCapsule;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
        onExit: (_) => setState(() => _hovered = false),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: SizedBox.square(
            dimension: 34,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: borderRadius,
                    color: Colors.white.withValues(
                      alpha: _hovered ? 0.16 : 0.08,
                    ),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: widget.onPressed,
                    borderRadius: borderRadius,
                    child: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: enabled
                          ? AppColors.textPrimary
                          : AppColors.textTertiary,
                    ),
                  ),
                ),
                Positioned.fill(
                  child: LiquidGlassRim(
                    borderRadius: borderRadius,
                    intensity: _hovered ? 0.9 : 0.65,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LibraryFilterDialog extends StatefulWidget {
  const LibraryFilterDialog({
    super.key,
    required this.initialValue,
    this.availableTags = const [],
  });

  final LibraryFilters initialValue;
  final List<String> availableTags;

  @override
  State<LibraryFilterDialog> createState() => _LibraryFilterDialogState();
}

class _LibraryFilterDialogState extends State<LibraryFilterDialog> {
  late MediaLibraryKindFilter _kind = widget.initialValue.kind;
  late MediaLibraryStatusFilter _status = widget.initialValue.status;
  late MediaResolutionFilter _resolution = widget.initialValue.resolution;
  late double? _minCommunityRating = widget.initialValue.minCommunityRating;
  late bool _collapseBoxSets = widget.initialValue.collapseBoxSets;
  late String? _tag = widget.initialValue.tag;
  late final TextEditingController _yearController = TextEditingController(
    text: widget.initialValue.productionYear?.toString() ?? '',
  );
  String? _yearError;
  String _tagSearchQuery = '';

  @override
  void dispose() {
    _yearController.dispose();
    super.dispose();
  }

  void _apply() {
    final text = _yearController.text.trim();
    final year = text.isEmpty ? null : int.tryParse(text);
    final maxYear = DateTime.now().year + 1;
    if (text.isNotEmpty && (year == null || year < 1888 || year > maxYear)) {
      setState(() => _yearError = '请输入 1888–$maxYear 之间的年份');
      return;
    }
    Navigator.of(context).pop(
      LibraryFilters(
        kind: _kind,
        status: _status,
        resolution: _resolution,
        minCommunityRating: _minCommunityRating,
        productionYear: year,
        collapseBoxSets: _collapseBoxSets,
        tag: _tag,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('筛选媒体库'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('内容类型', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in MediaLibraryKindFilter.values)
                    FilterChip(
                      label: Text(option.label),
                      selected: _kind == option,
                      onSelected: (_) => setState(() => _kind = option),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              const Text('观看状态', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in MediaLibraryStatusFilter.values)
                    FilterChip(
                      label: Text(option.label),
                      selected: _status == option,
                      onSelected: (_) => setState(() => _status = option),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              const Text('画质规格', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in MediaResolutionFilter.values)
                    FilterChip(
                      label: Text(option.label),
                      selected: _resolution == option,
                      onSelected: (_) => setState(() => _resolution = option),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              const Text('最低评分', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final rating in [null, 6.0, 7.0, 8.0])
                    FilterChip(
                      label: Text(
                        rating == null
                            ? '全部评分'
                            : '${rating.toStringAsFixed(1)}+ 分',
                      ),
                      selected: _minCommunityRating == rating,
                      onSelected: (_) =>
                          setState(() => _minCommunityRating = rating),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              TextField(
                key: const ValueKey('library-year-filter'),
                controller: _yearController,
                keyboardType: TextInputType.number,
                onChanged: (_) {
                  if (_yearError != null) setState(() => _yearError = null);
                },
                decoration: InputDecoration(
                  labelText: '上映年份',
                  hintText: '留空表示所有年份',
                  errorText: _yearError,
                  prefixIcon: const Icon(Icons.calendar_month_rounded),
                ),
              ),
              const SizedBox(height: 22),
              const Text('合集展示', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              FilterChip(
                key: const ValueKey('library-collapse-boxsets-filter'),
                label: const Text('按合集分组'),
                selected: _collapseBoxSets,
                onSelected: (selected) =>
                    setState(() => _collapseBoxSets = selected),
              ),
              const SizedBox(height: 6),
              Text(
                _collapseBoxSets
                    ? '已开启：属于同一合集的影片将收拢为一个合集卡片展示。'
                    : '未开启（默认）：平铺展示所有独立影片，不按合集或演员名收束聚集。',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textTertiary,
                ),
              ),
              if (widget.availableTags.isNotEmpty) ...[
                const SizedBox(height: 22),
                Row(
                  children: [
                    const Text(
                      '标签分类',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (_tag != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        '已选: #$_tag',
                        style: const TextStyle(
                          color: AppColors.spotlight,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
                if (widget.availableTags.length > 8) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 36,
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: '搜索标签...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 16),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                        border: OutlineInputBorder(
                          borderRadius: AppRadius.borderInput,
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: 0.15),
                          ),
                        ),
                      ),
                      style: const TextStyle(fontSize: 12),
                      onChanged: (val) => setState(
                        () => _tagSearchQuery = val.trim().toLowerCase(),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilterChip(
                      label: const Text('全部标签'),
                      selected: _tag == null,
                      onSelected: (_) => setState(() => _tag = null),
                    ),
                    for (final tag in widget.availableTags.where(
                      (t) =>
                          _tagSearchQuery.isEmpty ||
                          t.toLowerCase().contains(_tagSearchQuery),
                    ))
                      FilterChip(
                        key: ValueKey('tag-filter-$tag'),
                        label: Text('#$tag'),
                        selected: _tag == tag,
                        onSelected: (selected) =>
                            setState(() => _tag = selected ? tag : null),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            setState(() {
              _kind = MediaLibraryKindFilter.all;
              _status = MediaLibraryStatusFilter.all;
              _resolution = MediaResolutionFilter.all;
              _minCommunityRating = null;
              _collapseBoxSets = false;
              _tag = null;
              _tagSearchQuery = '';
              _yearController.clear();
              _yearError = null;
            });
          },
          child: const Text('重置'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _apply, child: const Text('应用筛选')),
      ],
    );
  }
}

class LibraryBreadcrumb extends StatelessWidget {
  const LibraryBreadcrumb({
    super.key,
    required this.path,
    required this.onSelected,
  });

  final List<MediaItem> path;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      runSpacing: 4,
      children: [
        for (var index = 0; index < path.length; index++) ...[
          if (index > 0)
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.textTertiary,
            ),
          TextButton(
            onPressed: index == path.length - 1
                ? null
                : () => onSelected(index),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: Text(path[index].name),
          ),
        ],
      ],
    );
  }
}

class LibrarySelector extends StatelessWidget {
  const LibrarySelector({
    super.key,
    required this.libraries,
    required this.selectedId,
    required this.onSelected,
  });

  final List<MediaItem> libraries;
  final String? selectedId;
  final ValueChanged<MediaItem> onSelected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = constraints.maxWidth < 640
            ? (constraints.maxWidth * 0.76).clamp(220.0, 300.0)
            : 210.0;
        return PeekHorizontalRail(
          railId: 'library-selector',
          semanticLabel: '选择媒体库',
          height: 86,
          itemCount: libraries.length,
          itemExtent: cardWidth,
          spacing: 12,
          itemBuilder: (context, index) {
            final library = libraries[index];
            return _LibraryChoice(
              library: library,
              selected: library.id == selectedId,
              onSelected: onSelected,
            );
          },
        );
      },
    );
  }
}

class _LibraryChoice extends StatelessWidget {
  const _LibraryChoice({
    required this.library,
    required this.selected,
    required this.onSelected,
  });

  final MediaItem library;
  final bool selected;
  final ValueChanged<MediaItem> onSelected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: AppRadius.borderCard,
        child: InkWell(
          onTap: () => onSelected(library),
          borderRadius: AppRadius.borderCard,
          child: AnimatedContainer(
            duration: AppMotion.fast,
            height: 86,
            padding: const EdgeInsets.all(14),
            decoration: AppGlass.decoration(
              radius: AppRadius.card,
              selected: selected,
            ),
            child: Row(
              children: [
                _LibraryIcon(item: library, selected: selected),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        library.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        selected ? '正在浏览' : '打开媒体库',
                        style: const TextStyle(
                          color: AppColors.textTertiary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LibraryIcon extends StatelessWidget {
  const _LibraryIcon({required this.item, required this.selected});

  final MediaItem item;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: selected
            ? AppColors.spotlight.withValues(alpha: 0.12)
            : AppColors.surfaceHigh,
        borderRadius: AppRadius.borderInput,
      ),
      child: PeekMediaImage(
        uri: item.imageUri,
        headers: item.imageHeaders,
        kind: PeekMediaImageKind.library,
        placeholderBackground: selected
            ? AppColors.spotlight.withValues(alpha: 0.12)
            : AppColors.surfaceHigh,
        placeholderIconColor: selected
            ? AppColors.spotlight
            : AppColors.textTertiary,
        placeholderIconSize: 22,
      ),
    );
  }
}
