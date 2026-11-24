import 'dart:async';

import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/playback_settings.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:embyplayer/src/features/player/domain/playback_queue.dart';
import 'package:flutter/material.dart';

String formatPlaybackQueueTime(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60);
  final seconds = value.inSeconds.remainder(60);
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

Color subtitleForegroundColor(SubtitleAppearance appearance) {
  return switch (appearance) {
    SubtitleAppearance.cinema => Colors.white,
    // dart-define-allow-color: warm subtitle foreground ink
    SubtitleAppearance.warm => const Color(0xFFFFE79A),
    SubtitleAppearance.highContrast => Colors.white,
  };
}

Color subtitleBackgroundColor(SubtitleAppearance appearance) {
  return appearance == SubtitleAppearance.highContrast
      ? Colors.black.withValues(alpha: 0xC4 / 255)
      : Colors.transparent;
}

List<Shadow> subtitleTextShadows(SubtitleAppearance appearance) {
  if (appearance == SubtitleAppearance.highContrast) return const [];
  return const [
    Shadow(color: Colors.black, blurRadius: 5, offset: Offset(0, 2)),
    Shadow(color: Colors.black, blurRadius: 10),
  ];
}

class TrackMenuOption {
  const TrackMenuOption({
    required this.title,
    required this.detail,
    required this.selected,
    required this.onSelected,
  });

  final String title;
  final String detail;
  final bool selected;
  final Future<void> Function() onSelected;
}

class PlaybackEpisodeSheet extends StatelessWidget {
  const PlaybackEpisodeSheet({super.key, required this.queue});

  final PlaybackQueue queue;

  String _queueItemTitle(MediaItem item) {
    final season = item.parentIndexNumber;
    final episode = item.indexNumber;
    final prefix = season == 0
        ? '特别篇${episode == null ? '' : ' ${episode.toString().padLeft(2, '0')}'}'
        : season == null && episode == null
        ? ''
        : 'S${(season ?? 0).toString().padLeft(2, '0')}'
              'E${(episode ?? 0).toString().padLeft(2, '0')}';
    return prefix.isEmpty ? item.name : '$prefix · ${item.name}';
  }

  String _queueItemStatus(MediaItem item, bool selected) {
    if (selected) return '正在播放';
    if (item.resumePosition > Duration.zero) {
      return '上次看到 ${formatPlaybackQueueTime(item.resumePosition)}';
    }
    if (item.played) return '已播放';
    return item.runTime == null
        ? '未播放'
        : '时长 ${formatPlaybackQueueTime(item.runTime!)}';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: GlassSurface(
            radius: 24,
            blur: AppGlass.blurPanel,
            tint: AppColors.glassStrong,
            elevated: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620, maxHeight: 640),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 14, 12),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.video_collection_rounded,
                          color: AppColors.spotlight,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '选集',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${queue.items.length} 集 · 当前第 ${queue.currentIndex + 1} 集',
                                style: const TextStyle(
                                  color: AppColors.textTertiary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: '关闭',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: PeekSmoothScroll(
                      child: ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
                        itemCount: queue.items.length,
                        itemBuilder: (context, index) {
                          final item = queue.items[index];
                          final selected = index == queue.currentIndex;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Material(
                              color: selected
                                  ? AppColors.glassSelected
                                  : Colors.transparent,
                              borderRadius: AppRadius.borderMenu,
                              child: InkWell(
                                key: ValueKey('episode-$index'),
                                borderRadius: AppRadius.borderMenu,
                                onTap: selected
                                    ? null
                                    : () => Navigator.of(context).pop(index),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 30,
                                        child: selected
                                            ? const Icon(
                                                Icons.play_arrow_rounded,
                                                color: AppColors.spotlight,
                                              )
                                            : Text(
                                                '${index + 1}',
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  color: AppColors.textTertiary,
                                                  fontFamily: 'Cascadia Mono',
                                                  fontSize: 11,
                                                ),
                                              ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _queueItemTitle(item),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              _queueItemStatus(item, selected),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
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
                        },
                      ),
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

class PlaybackSubtitleSheet extends StatefulWidget {
  const PlaybackSubtitleSheet({
    super.key,
    required this.preferences,
    required this.options,
    required this.onPreferencesChanged,
    this.onPickLocalSubtitle,
    this.onOpenOnlineSubtitles,
  });

  final SubtitlePreferences preferences;
  final List<TrackMenuOption> options;
  final ValueChanged<SubtitlePreferences> onPreferencesChanged;
  final VoidCallback? onPickLocalSubtitle;
  final VoidCallback? onOpenOnlineSubtitles;

  @override
  State<PlaybackSubtitleSheet> createState() => _PlaybackSubtitleSheetState();
}

class _PlaybackSubtitleSheetState extends State<PlaybackSubtitleSheet> {
  late SubtitlePreferences _preferences = widget.preferences;

  void _update(SubtitlePreferences preferences) {
    setState(() => _preferences = preferences);
    widget.onPreferencesChanged(preferences);
  }

  void _adjustDelay(int delta) {
    _update(
      _preferences.copyWith(
        delayMilliseconds: (_preferences.delayMilliseconds + delta).clamp(
          -10000,
          10000,
        ),
      ),
    );
  }

  static String _subtitleDelayLabel(int milliseconds) {
    if (milliseconds == 0) return '0.0 秒';
    final seconds = milliseconds / 1000;
    return '${seconds > 0 ? '+' : ''}${seconds.toStringAsFixed(1)} 秒';
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: GlassSurface(
            radius: 24,
            blur: AppGlass.blurPanel,
            tint: AppColors.glassStrong,
            elevated: true,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 640,
                maxHeight: height * 0.88,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 14, 10),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.subtitles_rounded,
                          color: AppColors.spotlight,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '字幕与显示',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                '调整会即时应用，并自动用于下次播放',
                                style: TextStyle(
                                  color: AppColors.textTertiary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: '关闭',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  if (widget.onPickLocalSubtitle != null ||
                      widget.onOpenOnlineSubtitles != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          if (widget.onPickLocalSubtitle != null)
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.of(context).pop();
                                  widget.onPickLocalSubtitle!();
                                },
                                icon: const Icon(
                                  Icons.folder_open_rounded,
                                  size: 17,
                                ),
                                label: const Text('加载本地字幕'),
                              ),
                            ),
                          if (widget.onPickLocalSubtitle != null &&
                              widget.onOpenOnlineSubtitles != null)
                            const SizedBox(width: 10),
                          if (widget.onOpenOnlineSubtitles != null)
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.of(context).pop();
                                  widget.onOpenOnlineSubtitles!();
                                },
                                icon: const Icon(
                                  Icons.cloud_download_rounded,
                                  size: 17,
                                ),
                                label: const Text('在线搜索字幕'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Flexible(
                    child: PeekSmoothScroll(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
                        children: [
                          Container(
                            key: const ValueKey('subtitle-preview'),
                            height: 92,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                // dart-define-allow-color: subtitle preview matte gradient
                                colors: [Color(0xFF1D2230), Color(0xFF090B10)],
                              ),
                              borderRadius: AppRadius.borderCard,
                            ),
                            child: Text(
                              '在光影之间，故事正在发生。',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                height: 1.35,
                                fontSize: _preferences.fontSize.clamp(18, 32),
                                color: subtitleForegroundColor(
                                  _preferences.appearance,
                                ),
                                backgroundColor: subtitleBackgroundColor(
                                  _preferences.appearance,
                                ),
                                fontWeight: FontWeight.w600,
                                shadows: subtitleTextShadows(
                                  _preferences.appearance,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          const _SheetLabel('字幕风格'),
                          const SizedBox(height: 9),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final appearance
                                  in SubtitleAppearance.values)
                                ChoiceChip(
                                  key: ValueKey(
                                    'subtitle-style-${appearance.name}',
                                  ),
                                  label: Text(appearance.label),
                                  selected:
                                      _preferences.appearance == appearance,
                                  onSelected: (_) => _update(
                                    _preferences.copyWith(
                                      appearance: appearance,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _PreferenceSlider(
                            label: '字号',
                            valueLabel: '${_preferences.fontSize.round()} px',
                            value: _preferences.fontSize,
                            min: 18,
                            max: 42,
                            divisions: 12,
                            onChanged: (value) =>
                                _update(_preferences.copyWith(fontSize: value)),
                          ),
                          _PreferenceSlider(
                            label: '垂直位置',
                            valueLabel:
                                '距底部 ${_preferences.bottomPadding.round()} px',
                            value: _preferences.bottomPadding,
                            min: 48,
                            max: 180,
                            divisions: 11,
                            onChanged: (value) => _update(
                              _preferences.copyWith(bottomPadding: value),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '字幕延迟',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    SizedBox(height: 3),
                                    Text(
                                      '正值延后，负值提前',
                                      style: TextStyle(
                                        color: AppColors.textTertiary,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton.outlined(
                                key: const ValueKey('subtitle-delay-minus'),
                                tooltip: '字幕提前 0.1 秒',
                                onPressed: () => _adjustDelay(-100),
                                icon: const Icon(Icons.remove_rounded),
                              ),
                              SizedBox(
                                width: 82,
                                child: TextButton(
                                  key: const ValueKey('subtitle-delay-reset'),
                                  onPressed: () => _update(
                                    _preferences.copyWith(delayMilliseconds: 0),
                                  ),
                                  child: Text(
                                    _subtitleDelayLabel(
                                      _preferences.delayMilliseconds,
                                    ),
                                    style: const TextStyle(
                                      fontFamily: 'Cascadia Mono',
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton.outlined(
                                key: const ValueKey('subtitle-delay-plus'),
                                tooltip: '字幕延后 0.1 秒',
                                onPressed: () => _adjustDelay(100),
                                icon: const Icon(Icons.add_rounded),
                              ),
                            ],
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 18),
                            child: Divider(height: 1),
                          ),
                          const _SheetLabel('字幕轨道'),
                          const SizedBox(height: 8),
                          for (final option in widget.options)
                            Material(
                              color: option.selected
                                  ? AppColors.glassSelected
                                  : Colors.transparent,
                              borderRadius: AppRadius.borderMenu,
                              child: InkWell(
                                borderRadius: AppRadius.borderMenu,
                                onTap: () {
                                  Navigator.of(context).pop();
                                  unawaited(option.onSelected());
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 28,
                                        child: option.selected
                                            ? const Icon(
                                                Icons.check_rounded,
                                                color: AppColors.spotlight,
                                                size: 20,
                                              )
                                            : null,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              option.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              option.detail,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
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
    );
  }
}

class _SheetLabel extends StatelessWidget {
  const _SheetLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      style: const TextStyle(
        color: AppColors.textTertiary,
        fontFamily: 'Cascadia Mono',
        fontSize: 9,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _PreferenceSlider extends StatelessWidget {
  const _PreferenceSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              valueLabel,
              style: const TextStyle(
                color: AppColors.textTertiary,
                fontFamily: 'Cascadia Mono',
                fontSize: 10,
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class PlaybackChapterSheet extends StatelessWidget {
  const PlaybackChapterSheet({
    super.key,
    required this.chapters,
    required this.position,
  });

  final List<MediaChapter> chapters;
  final Duration position;

  @override
  Widget build(BuildContext context) {
    var currentIndex = 0;
    for (var index = 0; index < chapters.length; index++) {
      if (chapters[index].startPosition <= position) currentIndex = index;
    }
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: GlassSurface(
            radius: 24,
            blur: AppGlass.blurPanel,
            tint: AppColors.glassStrong,
            elevated: true,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 600,
                maxHeight: MediaQuery.sizeOf(context).height * 0.78,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 14, 12),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.bookmarks_rounded,
                          color: AppColors.spotlight,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '章节导航',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '共 ${chapters.length} 个章节',
                                style: const TextStyle(
                                  color: AppColors.textTertiary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: '关闭',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: PeekSmoothScroll(
                      child: ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
                        itemCount: chapters.length,
                        itemBuilder: (context, index) {
                          final chapter = chapters[index];
                          final selected = index == currentIndex;
                          return Material(
                            color: selected
                                ? AppColors.glassSelected
                                : Colors.transparent,
                            borderRadius: AppRadius.borderMenu,
                            child: InkWell(
                              key: ValueKey('chapter-option-$index'),
                              borderRadius: AppRadius.borderMenu,
                              onTap: () => Navigator.of(
                                context,
                              ).pop(chapter.startPosition),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 48,
                                      child: Text(
                                        'CH ${(index + 1).toString().padLeft(2, '0')}',
                                        style: TextStyle(
                                          color: selected
                                              ? AppColors.spotlight
                                              : AppColors.textTertiary,
                                          fontFamily: 'Cascadia Mono',
                                          fontSize: 9,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        chapter.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      formatPlaybackQueueTime(
                                        chapter.startPosition,
                                      ),
                                      style: const TextStyle(
                                        color: AppColors.textTertiary,
                                        fontFamily: 'Cascadia Mono',
                                        fontSize: 10,
                                      ),
                                    ),
                                    if (selected) ...[
                                      const SizedBox(width: 10),
                                      const Icon(
                                        Icons.graphic_eq_rounded,
                                        color: AppColors.spotlight,
                                        size: 18,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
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

class PlaybackTrackSheet extends StatelessWidget {
  const PlaybackTrackSheet({
    super.key,
    required this.title,
    required this.icon,
    required this.options,
    required this.emptyMessage,
  });

  final String title;
  final IconData icon;
  final List<TrackMenuOption> options;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: GlassSurface(
            radius: 24,
            blur: AppGlass.blurPanel,
            tint: AppColors.glassStrong,
            elevated: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560, maxHeight: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 14, 12),
                    child: Row(
                      children: [
                        Icon(icon, color: AppColors.spotlight),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          tooltip: '关闭',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: options.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(28),
                            child: Text(
                              emptyMessage,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.textTertiary,
                              ),
                            ),
                          )
                        : PeekSmoothScroll(
                            child: ListView.builder(
                              shrinkWrap: true,
                              padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
                              itemCount: options.length,
                              itemBuilder: (context, index) {
                                final option = options[index];
                                return Material(
                                  color: option.selected
                                      ? AppColors.glassSelected
                                      : Colors.transparent,
                                  borderRadius: AppRadius.borderMenu,
                                  child: InkWell(
                                    borderRadius: AppRadius.borderMenu,
                                    onTap: () {
                                      Navigator.of(context).pop();
                                      unawaited(option.onSelected());
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 13,
                                      ),
                                      child: Row(
                                        children: [
                                          SizedBox(
                                            width: 28,
                                            child: option.selected
                                                ? const Icon(
                                                    Icons.check_rounded,
                                                    color: AppColors.spotlight,
                                                    size: 20,
                                                  )
                                                : null,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  option.title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  option.detail,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color:
                                                        AppColors.textTertiary,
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
                                );
                              },
                            ),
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
