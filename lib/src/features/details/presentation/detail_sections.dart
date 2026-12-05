import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_3d_card.dart';
import 'package:embyplayer/src/core/presentation/peek_horizontal_rail.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:embyplayer/src/core/utils/media_formatters.dart';
import 'package:embyplayer/src/features/details/presentation/detail_hero_section.dart';
import 'package:embyplayer/src/features/player/presentation/global_playback_coordinator.dart';
import 'package:embyplayer/src/features/scrobble/presentation/bangumi_summary_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class EpisodePickerSection extends StatelessWidget {
  const EpisodePickerSection({
    super.key,
    required this.item,
    required this.seasonNumbers,
    required this.selectedSeason,
    required this.episodes,
    required this.planningEpisodeId,
    required this.onSelectSeason,
    required this.onPlayEpisode,
  });

  final MediaItem item;
  final List<int> seasonNumbers;
  final int selectedSeason;
  final List<MediaItem> episodes;
  final String? planningEpisodeId;
  final ValueChanged<int> onSelectSeason;
  final ValueChanged<MediaItem> onPlayEpisode;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: detailCardDecoration(
        glowColor: AppColors.glowBlue.withValues(alpha: 0x22 / 255),
        borderOpacity: 0.16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.video_library_rounded,
                size: 20,
                color: AppColors.spotlight,
              ),
              const SizedBox(width: 8),
              Text(
                '剧集选集',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
              const Spacer(),
              Text(
                '本季共 ${episodes.length} 集',
                style: const TextStyle(
                  color: AppColors.textTertiary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (seasonNumbers.length > 1) ...[
            PeekSmoothScroll(
              scrollDirection: Axis.horizontal,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: seasonNumbers.map((season) {
                    final isSelected = season == selectedSeason;
                    final label = season == 0 ? '特别篇' : '第 $season 季';
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(label),
                        selected: isSelected,
                        onSelected: (_) => onSelectSeason(season),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 18),
          ],
          PeekHorizontalRail(
            railId: 'detail-episodes-$selectedSeason',
            semanticLabel: '剧集列表',
            height: 240,
            itemCount: episodes.length,
            itemExtent: 280,
            itemBuilder: (context, index) {
              final ep = episodes[index];
              return _EpisodeCard(
                episode: ep,
                isPlanning: planningEpisodeId == ep.id,
                onPlay: () => onPlayEpisode(ep),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _EpisodeCard extends ConsumerWidget {
  const _EpisodeCard({
    required this.episode,
    required this.isPlanning,
    required this.onPlay,
  });

  final MediaItem episode;
  final bool isPlanning;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final livePos = ref.watch(
      globalPlaybackCoordinatorProvider.select(
        (s) => s.positionFor(episode.id),
      ),
    );
    final effectiveResume = (livePos != null && livePos > Duration.zero)
        ? livePos
        : episode.resumePosition;
    final epNum = episode.indexNumber != null ? 'E${episode.indexNumber}' : '';
    final hasResume = effectiveResume > Duration.zero;

    return Container(
      width: 280,
      margin: const EdgeInsets.only(right: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: AppRadius.borderRadius,
          onTap: isPlanning ? null : onPlay,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: AppRadius.borderRadius,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.12),
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: AppRadius.circular,
                  ),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        PeekMediaImage(
                          uri: episode.backdropUri ?? episode.imageUri,
                          headers: episode.imageHeaders,
                          kind: PeekMediaImageKind.backdrop,
                          memCacheWidth: 480,
                          fadeInDuration: Duration.zero,
                          fadeOutDuration: Duration.zero,
                          budgeted: true,
                        ),
                        Container(color: Colors.black.withValues(alpha: 0.25)),
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isPlanning
                                  ? Colors.black54
                                  : AppColors.spotlight.withValues(alpha: 0.85),
                              shape: BoxShape.circle,
                            ),
                            child: isPlanning
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.play_arrow_rounded,
                                    color: Colors.black,
                                    size: 22,
                                  ),
                          ),
                        ),
                        if (epNum.isNotEmpty)
                          Positioned(
                            top: 8,
                            left: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.75),
                                borderRadius: AppRadius.borderRadius,
                              ),
                              child: Text(
                                epNum,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        if (hasResume &&
                            episode.runTime != null &&
                            episode.runTime!.inMilliseconds > 0)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: LinearProgressIndicator(
                              value:
                                  (effectiveResume.inMilliseconds /
                                          episode.runTime!.inMilliseconds)
                                      .clamp(0.0, 1.0),
                              backgroundColor: Colors.black45,
                              color: AppColors.spotlight,
                              minHeight: 3,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        episode.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        episode.runTime != null &&
                                episode.runTime!.inMinutes > 0
                            ? '${episode.runTime!.inMinutes} 分钟'
                            : '单集',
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

class OverviewAndSpecsBento extends StatelessWidget {
  const OverviewAndSpecsBento({
    super.key,
    required this.item,
    this.selectedMediaSourceId,
    this.onSelectMediaSource,
    this.onTapTag,
  });

  final MediaItem item;
  final String? selectedMediaSourceId;
  final ValueChanged<String>? onSelectMediaSource;
  final ValueChanged<String>? onTapTag;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        final overviewWidget = _OverviewCard(item: item, onTapTag: onTapTag);
        final specsWidget = _MediaSpecsCard(
          item: item,
          selectedMediaSourceId: selectedMediaSourceId,
          onSelectMediaSource: onSelectMediaSource,
        );

        final bangumiCard = BangumiSummaryCard(
          mediaName: item.seriesName ?? item.name,
        );

        if (!isWide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              overviewWidget,
              bangumiCard,
              const SizedBox(height: 20),
              specsWidget,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [overviewWidget, bangumiCard],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(flex: 2, child: specsWidget),
          ],
        );
      },
    );
  }
}

class _OverviewCard extends StatefulWidget {
  const _OverviewCard({required this.item, this.onTapTag});

  final MediaItem item;
  final ValueChanged<String>? onTapTag;

  @override
  State<_OverviewCard> createState() => _OverviewCardState();
}

class _OverviewCardState extends State<_OverviewCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final overviewText = widget.item.overview ?? '服务器暂未提供简介。';
    final isLongText = overviewText.length > 220;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: detailCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_stories_rounded,
                size: 20,
                color: AppColors.spotlight,
              ),
              const SizedBox(width: 8),
              Text(
                '剧情简介',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AnimatedCrossFade(
            duration: AppMotion.standard,
            crossFadeState: _expanded || !isLongText
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: Text(
              overviewText,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                height: 1.6,
                color: AppColors.textSecondary,
              ),
            ),
            secondChild: Text(
              overviewText,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                height: 1.6,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          if (isLongText) ...[
            const SizedBox(height: 8),
            InkWell(
              borderRadius: AppRadius.borderRadius,
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _expanded ? '收起简介' : '展开全部简介',
                      style: const TextStyle(
                        color: AppColors.spotlight,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: AppColors.spotlight,
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (widget.item.tags.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Divider(height: 1, color: Colors.white12),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Icons.label_rounded,
                  size: 16,
                  color: AppColors.spotlight,
                ),
                const SizedBox(width: 6),
                const Text(
                  '媒体标签',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '(${widget.item.tags.length})',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tag in widget.item.tags)
                  DetailTagChip(
                    key: ValueKey('overview-tag-$tag'),
                    tag: tag,
                    onTap: () => widget.onTapTag?.call(tag),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MediaSpecsCard extends StatelessWidget {
  const _MediaSpecsCard({
    required this.item,
    this.selectedMediaSourceId,
    this.onSelectMediaSource,
  });

  final MediaItem item;
  final String? selectedMediaSourceId;
  final ValueChanged<String>? onSelectMediaSource;

  @override
  Widget build(BuildContext context) {
    final activeSource = item.mediaSources.firstWhere(
      (s) => s.id == selectedMediaSourceId,
      orElse: () => item.mediaSources.isNotEmpty
          ? item.mediaSources.first
          : const MediaSourceInfo(id: '', name: ''),
    );
    final hasActive = activeSource.id.isNotEmpty;

    final width = hasActive ? (activeSource.width ?? item.width) : item.width;
    final height = hasActive
        ? (activeSource.height ?? item.height)
        : item.height;
    final videoCodec = hasActive
        ? (activeSource.videoCodec ?? item.videoCodec)
        : item.videoCodec;
    final videoRange = hasActive ? activeSource.videoRange : null;
    final audioCodec = hasActive ? activeSource.audioCodec : null;
    final bitrate = hasActive
        ? (activeSource.bitrate ?? item.bitrate)
        : item.bitrate;
    final container = hasActive
        ? (activeSource.container ?? item.container)
        : item.container;
    final fileSize = hasActive
        ? (activeSource.fileSize ?? item.fileSize)
        : item.fileSize;
    final path = hasActive
        ? (activeSource.path ?? item.sourcePath)
        : item.sourcePath;

    final entries = <_SpecEntry>[
      if (width != null && height != null)
        _SpecEntry(
          icon: Icons.hd_rounded,
          label: '画面分辨率',
          value: '$width × $height${width >= 3800 ? " (4K UHD)" : ""}',
        ),
      if (videoCodec != null && videoCodec.isNotEmpty)
        _SpecEntry(
          icon: Icons.movie_filter_rounded,
          label: '视频编码',
          value:
              videoCodec.toUpperCase() +
              (videoRange != null && videoRange.isNotEmpty
                  ? ' · $videoRange'
                  : ''),
        ),
      if (audioCodec != null && audioCodec.isNotEmpty)
        _SpecEntry(
          icon: Icons.audiotrack_rounded,
          label: '音频编码',
          value: audioCodec.toUpperCase(),
        ),
      if (bitrate != null && bitrate > 0)
        _SpecEntry(
          icon: Icons.speed_rounded,
          label: '总码率',
          value: '${(bitrate / (1000 * 1000)).toStringAsFixed(1)} Mbps',
        ),
      if (container != null && container.isNotEmpty)
        _SpecEntry(
          icon: Icons.folder_zip_rounded,
          label: '封装格式',
          value: container.toUpperCase(),
        ),
      if (fileSize != null)
        _SpecEntry(
          icon: Icons.storage_rounded,
          label: '文件大小',
          value: _formatBytes(fileSize),
        ),
      if (path != null && path.isNotEmpty)
        _SpecEntry(
          icon: Icons.insert_drive_file_rounded,
          label: item.isLocal ? '本地路径' : '服务端路径',
          value: path,
        ),
    ];

    if (entries.isEmpty) {
      entries.add(
        _SpecEntry(
          icon: Icons.info_outline_rounded,
          label: '媒体规格',
          value: item.isLocal ? '本地媒体资源' : '流媒体服务器源',
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: detailCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.analytics_rounded,
                size: 20,
                color: AppColors.spotlight,
              ),
              const SizedBox(width: 8),
              Text(
                '媒体规格档案',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          if (item.mediaSources.length > 1) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(
                  Icons.layers_rounded,
                  size: 15,
                  color: AppColors.spotlight,
                ),
                const SizedBox(width: 6),
                const Text(
                  '版本切换',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '(${item.mediaSources.length} 个规格源)',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final src in item.mediaSources)
                  _buildVersionCapsule(
                    src,
                    isSelected:
                        src.id ==
                        (selectedMediaSourceId ?? item.mediaSources.first.id),
                    onTap: () => onSelectMediaSource?.call(src.id),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(height: 1, color: Colors.white12),
          ],
          const SizedBox(height: 16),
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const Divider(height: 18, color: Colors.white10),
            Row(
              children: [
                Icon(entries[i].icon, size: 16, color: AppColors.textTertiary),
                const SizedBox(width: 8),
                Text(
                  entries[i].label,
                  style: const TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 12,
                  ),
                ),
                const Spacer(),
                Flexible(
                  child: Text(
                    entries[i].value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVersionCapsule(
    MediaSourceInfo source, {
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final labelParts = <String>[];
    if (source.resolutionLabel.isNotEmpty) {
      labelParts.add(source.resolutionLabel);
    }
    if (source.videoCodec != null && source.videoCodec!.isNotEmpty) {
      labelParts.add(source.videoCodec!.toUpperCase());
    }
    if (source.formattedFileSize.isNotEmpty) {
      labelParts.add(source.formattedFileSize);
    }
    final detail = labelParts.join(' · ');

    return InkWell(
      key: ValueKey('version-source-${source.id}'),
      borderRadius: AppRadius.borderRadius,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.spotlight.withValues(alpha: 0.18)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: AppRadius.borderRadius,
          border: Border.all(
            color: isSelected
                ? AppColors.spotlight
                : Colors.white.withValues(alpha: 0.15),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isSelected) ...[
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 13,
                    color: AppColors.spotlight,
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  source.name,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected ? AppColors.spotlight : Colors.white,
                  ),
                ),
              ],
            ),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                detail,
                style: TextStyle(
                  fontSize: 10,
                  color: isSelected
                      ? AppColors.spotlight.withValues(alpha: 0.85)
                      : AppColors.textTertiary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatBytes(int bytes) =>
      formatByteSize(bytes, kbDecimals: 0, includeBytesUnit: false);
}

class _SpecEntry {
  const _SpecEntry({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;
}

class CastSection extends StatelessWidget {
  const CastSection({super.key, required this.people, required this.onOpen});

  final List<MediaPerson> people;
  final ValueChanged<MediaPerson> onOpen;

  @override
  Widget build(BuildContext context) {
    final actors = people
        .where((person) {
          final type = person.type.toLowerCase();
          return type == 'actor' || type == 'gueststar';
        })
        .take(24)
        .toList();
    final visiblePeople = actors.isEmpty ? people.take(24).toList() : actors;
    if (visiblePeople.isEmpty) return const SizedBox.shrink();

    return _DetailPanel(
      eyebrow: 'CAST & CREW',
      title: '演员阵容',
      icon: Icons.group_rounded,
      child: PeekHorizontalRail(
        railId: 'detail-cast',
        semanticLabel: '演员阵容',
        height: 230,
        itemCount: visiblePeople.length,
        itemExtent: 128,
        itemBuilder: (context, index) => _PersonCard(
          person: visiblePeople[index],
          onOpen: () => onOpen(visiblePeople[index]),
        ),
      ),
    );
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({required this.person, required this.onOpen});

  final MediaPerson person;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '查看 ${person.name} 的全部作品',
      child: Tooltip(
        message: '查看 ${person.name} 的全部作品',
        child: SizedBox(
          width: 128,
          child: PeekTapAnchor(
            cornerRadius: AppRadius.value,
            child: Material(
              color: Colors.transparent,
              borderRadius: AppRadius.borderRadius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: ValueKey('person-card-${person.id}'),
                borderRadius: AppRadius.borderRadius,
                onTap: onOpen,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PeekTapAnchorTarget(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Container(
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceHigh,
                            borderRadius: AppRadius.borderRadius,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.12),
                              width: 1,
                            ),
                          ),
                          child: PeekMediaImage(
                            uri: person.imageUri,
                            headers: person.imageHeaders,
                            kind: PeekMediaImageKind.person,
                            memCacheWidth: 200,
                            fadeInDuration: Duration.zero,
                            fadeOutDuration: Duration.zero,
                            budgeted: true,
                            placeholderBackground: AppColors.surfaceHigh,
                            placeholderIcon: Icons.person_outline_rounded,
                            placeholderIconSize: 42,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
                      child: Text(
                        person.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 3, 2, 4),
                      child: Text(
                        person.role ?? _personTypeLabel(person.type),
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
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _personTypeLabel(String value) {
    return switch (value.toLowerCase()) {
      'actor' => '演员',
      'gueststar' => '客串',
      'director' => '导演',
      'writer' => '编剧',
      'producer' => '制片人',
      _ => value,
    };
  }
}

class SimilarSection extends StatelessWidget {
  const SimilarSection({super.key, required this.items, required this.onOpen});

  final List<MediaItem> items;
  final ValueChanged<MediaItem> onOpen;

  @override
  Widget build(BuildContext context) {
    return _DetailPanel(
      eyebrow: 'MORE LIKE THIS',
      title: '相似推荐',
      icon: Icons.recommend_rounded,
      child: PeekHorizontalRail(
        railId: 'detail-similar',
        semanticLabel: '相似推荐',
        height: 290,
        itemCount: items.length,
        itemExtent: 144,
        itemBuilder: (context, index) => _SimilarCard(
          item: items[index],
          onOpen: () => onOpen(items[index]),
        ),
      ),
    );
  }
}

class _SimilarCard extends StatelessWidget {
  const _SimilarCard({required this.item, required this.onOpen});

  final MediaItem item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 144,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onOpen,
          borderRadius: AppRadius.borderRadius,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: 2 / 3,
                  child: Peek3DCard(
                    onTap: onOpen,
                    borderRadius: AppRadius.value,
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        borderRadius: AppRadius.borderRadius,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                          width: 1,
                        ),
                      ),
                      child: PeekMediaImage(
                        uri: item.imageUri,
                        headers: item.imageHeaders,
                        kind: PeekMediaImageKind.poster,
                        memCacheWidth: 260,
                        fadeInDuration: Duration.zero,
                        fadeOutDuration: Duration.zero,
                        budgeted: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.productionYear?.toString() ?? item.kind.label,
                  style: const TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 11,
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

class CollectionSection extends StatelessWidget {
  const CollectionSection({
    super.key,
    required this.currentItem,
    required this.collection,
    required this.items,
    required this.onOpenItem,
  });

  final MediaItem currentItem;
  final MediaItem collection;
  final List<MediaItem> items;
  final ValueChanged<MediaItem> onOpenItem;

  @override
  Widget build(BuildContext context) {
    final countLabel = items.isNotEmpty ? '共 ${items.length} 部作品' : '';
    final title = countLabel.isNotEmpty
        ? '所属合集 · ${collection.name}（$countLabel）'
        : '所属合集 · ${collection.name}';

    return _DetailPanel(
      eyebrow: 'COLLECTION',
      title: title,
      icon: Icons.auto_awesome_motion_rounded,
      child: items.isEmpty
          ? _CollectionBannerCard(collection: collection)
          : PeekHorizontalRail(
              railId: 'detail-collection-${collection.id}',
              semanticLabel: '所属合集作品',
              height: 290,
              itemCount: items.length,
              itemExtent: 144,
              itemBuilder: (context, index) {
                final item = items[index];
                final isCurrent = item.id == currentItem.id;
                return _CollectionItemCard(
                  item: item,
                  isCurrent: isCurrent,
                  onOpen: () => onOpenItem(item),
                );
              },
            ),
    );
  }
}

class _CollectionItemCard extends StatelessWidget {
  const _CollectionItemCard({
    required this.item,
    required this.isCurrent,
    required this.onOpen,
  });

  final MediaItem item;
  final bool isCurrent;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 144,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isCurrent ? null : onOpen,
          borderRadius: AppRadius.borderRadius,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: 2 / 3,
                  child: Peek3DCard(
                    onTap: isCurrent ? null : onOpen,
                    borderRadius: AppRadius.value,
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        borderRadius: AppRadius.borderRadius,
                        border: Border.all(
                          color: isCurrent
                              ? AppColors.spotlight
                              : Colors.white.withValues(alpha: 0.12),
                          width: isCurrent ? 2 : 1,
                        ),
                        boxShadow: isCurrent
                            ? [
                                BoxShadow(
                                  color: AppColors.spotlight.withValues(
                                    alpha: 0.35,
                                  ),
                                  blurRadius: 12,
                                  spreadRadius: 1,
                                ),
                              ]
                            : null,
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          PeekMediaImage(
                            uri: item.imageUri,
                            headers: item.imageHeaders,
                            kind: PeekMediaImageKind.poster,
                            memCacheWidth: 260,
                            fadeInDuration: Duration.zero,
                            fadeOutDuration: Duration.zero,
                            budgeted: true,
                          ),
                          if (isCurrent)
                            Positioned(
                              top: 8,
                              right: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.75),
                                  borderRadius: AppRadius.borderRadius,
                                  border: Border.all(
                                    color: AppColors.spotlight.withValues(
                                      alpha: 0.6,
                                    ),
                                    width: 1,
                                  ),
                                ),
                                child: const Text(
                                  '当前',
                                  style: TextStyle(
                                    color: AppColors.spotlight,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w600,
                    color: isCurrent ? AppColors.spotlight : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.productionYear?.toString() ?? item.kind.label,
                  style: const TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 11,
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

class _CollectionBannerCard extends StatelessWidget {
  const _CollectionBannerCard({required this.collection});

  final MediaItem collection;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceLow,
        borderRadius: AppRadius.borderRadius,
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: [
          if (collection.imageUri != null) ...[
            ClipRRect(
              borderRadius: AppRadius.borderRadius,
              child: SizedBox(
                width: 60,
                height: 90,
                child: PeekMediaImage(
                  uri: collection.imageUri,
                  headers: collection.imageHeaders,
                  kind: PeekMediaImageKind.poster,
                  memCacheWidth: 180,
                  fadeInDuration: Duration.zero,
                  fadeOutDuration: Duration.zero,
                  budgeted: true,
                ),
              ),
            ),
            const SizedBox(width: 16),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  collection.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (collection.overview != null &&
                    collection.overview!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    collection.overview!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailPanel extends StatelessWidget {
  const _DetailPanel({
    required this.eyebrow,
    required this.title,
    required this.child,
    this.icon,
  });

  final String eyebrow;
  final String title;
  final Widget child;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: detailCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: AppColors.spotlight),
                const SizedBox(width: 8),
              ],
              Text(
                title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          child,
        ],
      ),
    );
  }
}

class DetailNotice extends StatelessWidget {
  const DetailNotice({
    super.key,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.error = false,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;
  final bool error;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: error
            ? AppColors.error.withValues(alpha: 0.12)
            : AppColors.glassSurface,
        borderRadius: AppRadius.borderRadius,
        border: Border.all(
          color: (error ? AppColors.error : AppColors.spotlight).withValues(
            alpha: 0.3,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: (error ? AppColors.error : Colors.black).withValues(
              alpha: 0.14,
            ),
            blurRadius: 18,
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(
            error ? Icons.error_outline_rounded : Icons.info_outline_rounded,
            color: error ? AppColors.error : AppColors.spotlight,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(message, style: const TextStyle(fontSize: 13.5)),
          ),
          TextButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}

class TagWorksDialog extends ConsumerStatefulWidget {
  const TagWorksDialog({
    super.key,
    required this.account,
    required this.tag,
    required this.onOpenMedia,
    this.onOpenInLibrary,
  });

  final AuthenticatedServer? account;
  final String tag;
  final ValueChanged<MediaItem> onOpenMedia;
  final VoidCallback? onOpenInLibrary;

  @override
  ConsumerState<TagWorksDialog> createState() => _TagWorksDialogState();
}

class _TagWorksDialogState extends ConsumerState<TagWorksDialog> {
  List<MediaItem> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_loadWorks);
  }

  Future<void> _loadWorks() async {
    final account = widget.account;
    if (account == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _items = const [];
        });
      }
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final service = ref.read(mediaLibraryProvider);
      final result = await service.getItems(
        account,
        tag: widget.tag,
        limit: 40,
      );
      if (mounted) {
        setState(() {
          _loading = false;
          _items = result.items;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '读取标签作品失败: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Container(
        width: 720,
        constraints: const BoxConstraints(maxHeight: 620),
        padding: const EdgeInsets.all(24),
        decoration: AppGlass.decoration(elevated: true),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.spotlight.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.label_rounded,
                    color: AppColors.spotlight,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '#${widget.tag}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _loading
                            ? '正在读取相关作品…'
                            : _items.isEmpty
                            ? '未找到相关作品'
                            : '共找到 ${_items.length} 部相关媒体',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.onOpenInLibrary != null)
                  TextButton.icon(
                    key: const ValueKey('tag-works-open-library'),
                    onPressed: widget.onOpenInLibrary,
                    icon: const Icon(Icons.filter_alt_rounded, size: 16),
                    label: const Text('在媒体库筛选'),
                  ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                  tooltip: '关闭',
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(height: 1, color: Colors.white12),
            const SizedBox(height: 16),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _error!,
                            style: const TextStyle(color: AppColors.error),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _loadWorks,
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    )
                  : _items.isEmpty
                  ? const Center(
                      child: Text(
                        '暂无包含该标签的其他内容',
                        style: TextStyle(color: AppColors.textTertiary),
                      ),
                    )
                  : GridView.builder(
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 140,
                            childAspectRatio: 0.62,
                            crossAxisSpacing: 16,
                            mainAxisSpacing: 16,
                          ),
                      itemCount: _items.length,
                      itemBuilder: (context, index) {
                        final it = _items[index];
                        return InkWell(
                          key: ValueKey('tag-work-${it.id}'),
                          onTap: () => widget.onOpenMedia(it),
                          borderRadius: AppRadius.borderRadius,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Container(
                                  clipBehavior: Clip.antiAlias,
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceHigh,
                                    borderRadius: AppRadius.borderRadius,
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.12,
                                      ),
                                      width: 1,
                                    ),
                                  ),
                                  child: PeekMediaImage(
                                    uri: it.imageUri,
                                    headers: it.imageHeaders,
                                    kind: PeekMediaImageKind.poster,
                                    memCacheWidth: 260,
                                    fadeInDuration: Duration.zero,
                                    fadeOutDuration: Duration.zero,
                                    budgeted: true,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                it.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                it.productionYear?.toString() ?? it.kind.label,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppColors.textTertiary,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
