import 'dart:math' as math;
import 'dart:ui';

import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/core/presentation/peek_subpage_top_bar.dart';
import 'package:embyplayer/src/features/details/presentation/detail_hero_layout.dart';
import 'package:embyplayer/src/features/player/presentation/global_playback_coordinator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

BoxDecoration detailCardDecoration({
  Color? glowColor,
  double borderOpacity = 0.15,
}) {
  return AppGlass.visionOSDecoration(
    tint: AppColors.canvasLift.withValues(alpha: 0.52),
    elevated: true,
    glowColor: glowColor ?? AppColors.sky.withValues(alpha: 0.10),
    borderOpacity: borderOpacity,
    topSheenOpacity: 0.08,
    bottomSheenOpacity: 0.02,
  );
}

class DetailFloatingNavBar extends StatelessWidget {
  const DetailFloatingNavBar({
    super.key,
    required this.item,
    required this.showTitle,
    required this.onBack,
  });

  final MediaItem item;
  final bool showTitle;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return PeekSubpageTopBar(
      title: item.name,
      showGlass: showTitle,
      onBack: onBack,
    );
  }
}

class DetailHeroSection extends StatelessWidget {
  const DetailHeroSection({
    super.key,
    required this.item,
    this.collectionName,
    this.onTapCollection,
    this.onTapTag,
    required this.loading,
    required this.playable,
    required this.planningPlayback,
    required this.updatingFavorite,
    required this.updatingPlayed,
    required this.canMarkPlayed,
    required this.showUserStateActions,
    required this.onPlay,
    required this.onPlayFromBeginning,
    this.onPlayExternal,
    required this.onToggleFavorite,
    required this.onTogglePlayed,
    this.onIdentify,
    this.onDownload,
  });

  final MediaItem item;
  final String? collectionName;
  final VoidCallback? onTapCollection;
  final ValueChanged<String>? onTapTag;
  final bool loading;
  final bool playable;
  final bool planningPlayback;
  final bool updatingFavorite;
  final bool updatingPlayed;
  final bool canMarkPlayed;
  final bool showUserStateActions;
  final VoidCallback onPlay;
  final VoidCallback onPlayFromBeginning;
  final VoidCallback? onPlayExternal;
  final VoidCallback onToggleFavorite;
  final VoidCallback onTogglePlayed;
  final VoidCallback? onIdentify;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Builder(
              builder: (context) {
                final layout = DetailHeroLayout.of(MediaQuery.sizeOf(context));
                final poster = _DetailHeroPoster(
                  item: item,
                  width: layout.posterWidth,
                );
                final copy = FlightChoreographedEntrance(
                  start: 0.12,
                  end: 0.62,
                  slideY: 14.0,
                  child: _DetailCopy(
                    item: item,
                    collectionName: collectionName,
                    onTapCollection: onTapCollection,
                    onTapTag: onTapTag,
                    compact: layout.compact,
                    playable: playable,
                    planningPlayback: planningPlayback,
                    updatingFavorite: updatingFavorite,
                    updatingPlayed: updatingPlayed,
                    canMarkPlayed: canMarkPlayed,
                    showUserStateActions: showUserStateActions,
                    onPlay: onPlay,
                    onPlayFromBeginning: onPlayFromBeginning,
                    onPlayExternal: onPlayExternal,
                    onToggleFavorite: onToggleFavorite,
                    onTogglePlayed: onTogglePlayed,
                    onIdentify: onIdentify,
                    onDownload: onDownload,
                  ),
                );

                return Padding(
                  padding: layout.padding,
                  child: layout.stacked
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: poster,
                            ),
                            const SizedBox(height: 18),
                            copy,
                          ],
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            poster,
                            const SizedBox(width: 40),
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 560,
                                  ),
                                  child: copy,
                                ),
                              ),
                            ),
                          ],
                        ),
                );
              },
            ),
          ),
        ),
        if (loading)
          const Positioned(
            top: 72,
            right: 24,
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
          ),
      ],
    );
  }
}

class DetailStageBackdrop extends StatelessWidget {
  const DetailStageBackdrop({
    super.key,
    required this.item,
    required this.scrollController,
  });

  final MediaItem item;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 820.0;
        final stageHeight = math.max(viewportHeight * 0.88, 820.0);

        final stage = RepaintBoundary(
          child: SizedBox(
            height: stageHeight,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _AmbientBloom(item: item),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.56, -0.32),
                      radius: 0.95,
                      colors: [
                        AppColors.sky.withValues(alpha: 0.12),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        AppColors.canvas.withValues(alpha: 0.88),
                        AppColors.canvas.withValues(alpha: 0.60),
                        AppColors.canvas.withValues(alpha: 0.24),
                      ],
                      stops: const [0.0, 0.46, 1.0],
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.canvas.withValues(alpha: 0.28),
                        AppColors.canvas.withValues(alpha: 0.36),
                        AppColors.canvas.withValues(alpha: 0.68),
                        AppColors.canvas.withValues(alpha: 0.94),
                        AppColors.canvas,
                      ],
                      stops: const [0.0, 0.32, 0.64, 0.86, 1.0],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

        return AnimatedBuilder(
          animation: scrollController,
          builder: (context, cachedStage) {
            final offset =
                scrollController.hasClients &&
                    scrollController.positions.length == 1
                ? math.max(0.0, scrollController.offset)
                : 0.0;
            final shift = -(offset * 0.28).clamp(0.0, stageHeight);
            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned(
                  top: shift,
                  left: 0,
                  right: 0,
                  height: stageHeight,
                  child: cachedStage!,
                ),
              ],
            );
          },
          child: stage,
        );
      },
    );
  }
}

class _AmbientBloom extends StatelessWidget {
  const _AmbientBloom({required this.item});

  final MediaItem item;

  static const double _overscan = 1.32;
  static const double _downsample = 4;
  static const double _sigma = 12;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth / _downsample;
        final height = constraints.maxHeight / _downsample;
        if (width < 1 || height < 1) return const SizedBox.shrink();
        return ClipRect(
          child: OverflowBox(
            minWidth: width,
            maxWidth: width,
            minHeight: height,
            maxHeight: height,
            child: Transform.scale(
              scale: _downsample * _overscan,
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(
                  sigmaX: _sigma,
                  sigmaY: _sigma,
                  tileMode: TileMode.decal,
                ),
                child: PeekMediaImage(
                  uri: item.imageUri,
                  headers: item.imageHeaders,
                  kind: PeekMediaImageKind.poster,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DetailHeroPoster extends StatelessWidget {
  const _DetailHeroPoster({required this.item, required this.width});

  final MediaItem item;
  final double width;

  @override
  Widget build(BuildContext context) {
    final poster = SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: DetailHeroLayout.posterAspectRatio,
        child: DetailPosterArt(item: item),
      ),
    );
    final flying = PeekSharedFlight.flyingOf(context);
    if (flying == null) return poster;
    return ValueListenableBuilder<bool>(
      valueListenable: flying,
      builder: (context, flying, child) => Visibility(
        visible: !flying,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: child!,
      ),
      child: poster,
    );
  }
}

class FlightChoreographedEntrance extends StatelessWidget {
  const FlightChoreographedEntrance({
    super.key,
    required this.start,
    required this.end,
    required this.slideY,
    required this.child,
  });

  final double start;
  final double end;
  final double slideY;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.isTest) return child;
    final animation = PeekSharedFlight.routeAnimationOf(context);
    if (animation == null) return child;
    return AnimatedBuilder(
      animation: animation,
      builder: (context, content) {
        final raw = animation.value;
        final settled =
            raw >= 0.999 || animation.status == AnimationStatus.reverse;
        final progress = settled
            ? 1.0
            : ((raw - start) / (end - start)).clamp(0.0, 1.0);
        final t = settled
            ? 1.0
            : const Cubic(0.22, 1.0, 0.36, 1.0).transform(progress);
        return Transform.translate(
          offset: settled ? Offset.zero : Offset(0.0, slideY * (1.0 - t)),
          child: Opacity(opacity: t, child: content),
        );
      },
      child: RepaintBoundary(child: child),
    );
  }
}

class FlightStaged extends StatefulWidget {
  const FlightStaged({super.key, this.frameDelay = 0, required this.child});

  final int frameDelay;
  final Widget child;

  @override
  State<FlightStaged> createState() => _FlightStagedState();
}

class _FlightStagedState extends State<FlightStaged> {
  bool _mounted = false;
  Animation<double>? _routeAnimation;
  AnimationStatusListener? _statusListener;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.isTest) {
      _mounted = true;
      return;
    }
    final anim = PeekSharedFlight.routeAnimationOf(context);
    if (anim == null || anim.status == AnimationStatus.completed) {
      _triggerMount();
      return;
    }
    if (_routeAnimation != anim) {
      if (_routeAnimation != null && _statusListener != null) {
        _routeAnimation!.removeStatusListener(_statusListener!);
      }
      _routeAnimation = anim;
      _statusListener = (status) {
        if (!_mounted && mounted) {
          if (status == AnimationStatus.completed ||
              status == AnimationStatus.reverse) {
            _triggerMount();
            _routeAnimation?.removeStatusListener(_statusListener!);
            _statusListener = null;
          }
        }
      };
      anim.addStatusListener(_statusListener!);
    }
  }

  void _triggerMount() {
    if (_mounted || !mounted) return;
    void schedule(int remaining) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _mounted) return;
        if (remaining <= 0) {
          setState(() => _mounted = true);
        } else {
          schedule(remaining - 1);
        }
      });
    }

    schedule(widget.frameDelay);
  }

  @override
  void dispose() {
    if (_routeAnimation != null && _statusListener != null) {
      _routeAnimation!.removeStatusListener(_statusListener!);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_mounted || AppMotion.isTest) return widget.child;
    return const SizedBox.shrink();
  }
}

class _DetailCopy extends ConsumerWidget {
  const _DetailCopy({
    required this.item,
    this.collectionName,
    this.onTapCollection,
    this.onTapTag,
    required this.compact,
    required this.playable,
    required this.planningPlayback,
    required this.updatingFavorite,
    required this.updatingPlayed,
    required this.canMarkPlayed,
    required this.showUserStateActions,
    required this.onPlay,
    required this.onPlayFromBeginning,
    this.onPlayExternal,
    required this.onToggleFavorite,
    required this.onTogglePlayed,
    this.onIdentify,
    this.onDownload,
  });

  final MediaItem item;
  final String? collectionName;
  final VoidCallback? onTapCollection;
  final ValueChanged<String>? onTapTag;
  final bool compact;
  final bool playable;
  final bool planningPlayback;
  final bool updatingFavorite;
  final bool updatingPlayed;
  final bool canMarkPlayed;
  final bool showUserStateActions;
  final VoidCallback onPlay;
  final VoidCallback onPlayFromBeginning;
  final VoidCallback? onPlayExternal;
  final VoidCallback onToggleFavorite;
  final VoidCallback onTogglePlayed;
  final VoidCallback? onIdentify;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final livePos = ref.watch(
      globalPlaybackCoordinatorProvider.select((s) => s.positionFor(item.id)),
    );
    final effectivePos = (livePos != null && livePos > Duration.zero)
        ? livePos
        : item.resumePosition;
    final resume = effectivePos > Duration.zero;
    final badges = _buildSpecBadges(item);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.spotlight.withValues(alpha: 0.16),
                borderRadius: AppRadius.borderRadius,
                border: Border.all(
                  color: AppColors.spotlight.withValues(alpha: 0.35),
                  width: 1,
                ),
              ),
              child: Text(
                item.kind.label,
                style: const TextStyle(
                  color: AppColors.spotlight,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ),
            if (collectionName != null && collectionName!.isNotEmpty) ...[
              const SizedBox(width: 8),
              InkWell(
                onTap: onTapCollection,
                borderRadius: AppRadius.borderRadius,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.cyan.withValues(alpha: 0.15),
                    borderRadius: AppRadius.borderRadius,
                    border: Border.all(
                      color: AppColors.cyan.withValues(alpha: 0.4),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.collections_bookmark_rounded,
                        size: 13,
                        color: AppColors.cyan,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '所属合集 · $collectionName',
                        style: const TextStyle(
                          color: AppColors.cyan,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (item.seriesName != null &&
                item.kind != MediaItemKind.series) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  item.seriesName!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Text(
          item.name,
          style: Theme.of(context).textTheme.displayLarge?.copyWith(
            fontSize: compact ? 26 : 34,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            height: 1.12,
            shadows: [
              Shadow(
                color: Colors.black.withValues(alpha: 0.6),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
        ),
        if (item.tagline != null && item.tagline!.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            '“${item.tagline!}”',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 15,
              fontStyle: FontStyle.italic,
              height: 1.3,
            ),
          ),
        ],
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: badges
              .map(
                (badge) => VisionGlassBadge(
                  label: badge.label,
                  accentColor: badge.highlightColor,
                  highlighted: badge.isHighlight,
                ),
              )
              .toList(),
        ),
        if (item.tags.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in item.tags.take(6))
                DetailTagChip(
                  key: ValueKey('detail-tag-$tag'),
                  tag: tag,
                  onTap: () => onTapTag?.call(tag),
                ),
              if (item.tags.length > 6)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: AppRadius.borderRadius,
                  ),
                  child: Text(
                    '+${item.tags.length - 6}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textTertiary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (playable) ...[
          const SizedBox(height: 28),
          _PlaybackActions(
            compact: compact,
            resume: resume,
            planning: planningPlayback,
            resumeLabel: _position(effectivePos),
            onPlay: onPlay,
            onPlayFromBeginning: onPlayFromBeginning,
            onPlayExternal: onPlayExternal,
          ),
        ],
        if (showUserStateActions) ...[
          const SizedBox(height: 14),
          _UserStateActions(
            compact: compact,
            favorite: item.favorite,
            played: item.played,
            canMarkPlayed: canMarkPlayed,
            updatingFavorite: updatingFavorite,
            updatingPlayed: updatingPlayed,
            onToggleFavorite: onToggleFavorite,
            onTogglePlayed: onTogglePlayed,
            onIdentify: onIdentify,
            onDownload: onDownload,
          ),
        ],
      ],
    );
  }

  List<_SpecData> _buildSpecBadges(MediaItem item) {
    final list = <_SpecData>[];
    if (item.productionYear != null) {
      list.add(_SpecData(label: '${item.productionYear}', isHighlight: false));
    }
    if (item.runTime != null && item.runTime!.inMinutes > 0) {
      list.add(
        _SpecData(label: '${item.runTime!.inMinutes} 分钟', isHighlight: false),
      );
    }
    if (item.communityRating != null) {
      list.add(
        _SpecData(
          label: '★ ${item.communityRating!.toStringAsFixed(1)}',
          isHighlight: true,
          highlightColor: AppColors.ratingGold,
        ),
      );
    }
    if (item.officialRating != null && item.officialRating!.isNotEmpty) {
      list.add(_SpecData(label: item.officialRating!, isHighlight: false));
    }
    if (item.width != null) {
      if (item.width! >= 3800 ||
          (item.height != null && item.height! >= 2100)) {
        list.add(const _SpecData(label: '4K UHD', isHighlight: true));
      } else if (item.width! >= 1900 ||
          (item.height != null && item.height! >= 1000)) {
        list.add(const _SpecData(label: '1080P', isHighlight: false));
      }
    }
    if (item.videoCodec != null && item.videoCodec!.isNotEmpty) {
      list.add(
        _SpecData(label: item.videoCodec!.toUpperCase(), isHighlight: false),
      );
    }
    if (item.mediaSources.length > 1) {
      list.add(
        _SpecData(
          label: '${item.mediaSources.length} 个版本可选',
          isHighlight: true,
          highlightColor: AppColors.spotlight,
        ),
      );
    }
    for (final genre in item.genres.take(3)) {
      list.add(_SpecData(label: genre, isHighlight: false));
    }
    if (item.isLocal) {
      list.add(const _SpecData(label: '本地资源', isHighlight: false));
    }
    return list;
  }

  String _position(Duration value) {
    final hours = value.inHours;
    final minutes = value.inMinutes.remainder(60);
    return hours > 0 ? '$hours 小时 $minutes 分' : '$minutes 分钟';
  }
}

class _SpecData {
  const _SpecData({
    required this.label,
    required this.isHighlight,
    this.highlightColor,
  });

  final String label;
  final bool isHighlight;
  final Color? highlightColor;
}

class DetailTagChip extends StatelessWidget {
  const DetailTagChip({super.key, required this.tag, this.onTap});

  final String tag;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.borderRadius,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.spotlight.withValues(alpha: 0.12),
            borderRadius: AppRadius.borderRadius,
            border: Border.all(
              color: AppColors.spotlight.withValues(alpha: 0.32),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '#$tag',
                style: const TextStyle(
                  color: AppColors.spotlight,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 8,
                  color: AppColors.spotlight.withValues(alpha: 0.7),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaybackActions extends StatelessWidget {
  const _PlaybackActions({
    required this.compact,
    required this.resume,
    required this.planning,
    required this.resumeLabel,
    required this.onPlay,
    required this.onPlayFromBeginning,
    this.onPlayExternal,
  });

  final bool compact;
  final bool resume;
  final bool planning;
  final String resumeLabel;
  final VoidCallback onPlay;
  final VoidCallback onPlayFromBeginning;
  final VoidCallback? onPlayExternal;

  @override
  Widget build(BuildContext context) {
    final primary = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppRadius.borderCapsule,
        boxShadow: [
          BoxShadow(
            color: AppColors.spotlight.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: FilledButton.icon(
        key: const ValueKey('detail-play-primary'),
        onPressed: planning ? null : onPlay,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.spotlight,
          foregroundColor: Colors.black,
          shape: const StadiumBorder(),
          elevation: 6,
          shadowColor: AppColors.spotlight.withValues(alpha: 0.4),
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
        ),
        icon: planning
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: Colors.black,
                ),
              )
            : const Icon(Icons.play_arrow_rounded, size: 22),
        label: Text(
          planning
              ? '正在加载播放…'
              : resume
              ? '继续播放 · $resumeLabel'
              : '立即播放',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
    );

    final restart = OutlinedButton.icon(
      onPressed: planning ? null : onPlayFromBeginning,
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
      ),
      icon: const Icon(Icons.replay_rounded, size: 18),
      label: const Text('从头播放', style: TextStyle(fontWeight: FontWeight.w600)),
    );

    final externalPlay = OutlinedButton.icon(
      key: const ValueKey('detail-play-external'),
      onPressed: planning ? null : onPlayExternal,
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
      ),
      icon: const Icon(Icons.open_in_new_rounded, size: 17),
      label: const Text('外部播放器', style: TextStyle(fontWeight: FontWeight.w600)),
    );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          primary,
          if (resume) ...[const SizedBox(height: 10), restart],
          if (onPlayExternal != null) ...[
            const SizedBox(height: 10),
            externalPlay,
          ],
        ],
      );
    }

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        primary,
        if (resume) restart,
        if (onPlayExternal != null) externalPlay,
      ],
    );
  }
}

class _UserStateActions extends StatelessWidget {
  const _UserStateActions({
    required this.compact,
    required this.favorite,
    required this.played,
    required this.canMarkPlayed,
    required this.updatingFavorite,
    required this.updatingPlayed,
    required this.onToggleFavorite,
    required this.onTogglePlayed,
    this.onIdentify,
    this.onDownload,
  });

  final bool compact;
  final bool favorite;
  final bool played;
  final bool canMarkPlayed;
  final bool updatingFavorite;
  final bool updatingPlayed;
  final VoidCallback onToggleFavorite;
  final VoidCallback onTogglePlayed;
  final VoidCallback? onIdentify;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final favoriteButton = OutlinedButton.icon(
      key: const ValueKey('detail-favorite-button'),
      onPressed: updatingFavorite ? null : onToggleFavorite,
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        backgroundColor: favorite
            ? AppColors.spotlight.withValues(alpha: 0.14)
            : null,
        foregroundColor: favorite ? AppColors.spotlight : Colors.white70,
        side: BorderSide(
          color: favorite
              ? AppColors.spotlight.withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.2),
        ),
      ),
      icon: updatingFavorite
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              size: 18,
            ),
      label: Text(favorite ? '已收藏' : '收藏'),
    );

    final playedButton = OutlinedButton.icon(
      key: const ValueKey('detail-played-button'),
      onPressed: updatingPlayed ? null : onTogglePlayed,
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        backgroundColor: played
            ? AppColors.success.withValues(alpha: 0.14)
            : null,
        foregroundColor: played ? AppColors.success : Colors.white70,
        side: BorderSide(
          color: played
              ? AppColors.success.withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.2),
        ),
      ),
      icon: updatingPlayed
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              played
                  ? Icons.check_circle_rounded
                  : Icons.check_circle_outline_rounded,
              size: 18,
            ),
      label: Text(played ? '已观看' : '标为已观看'),
    );

    final downloadButton = OutlinedButton.icon(
      key: const ValueKey('detail-download-button'),
      onPressed: onDownload,
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        foregroundColor: AppColors.cyan,
        side: BorderSide(color: AppColors.cyan.withValues(alpha: 0.35)),
      ),
      icon: const Icon(Icons.downloading_rounded, size: 18),
      label: const Text('离线缓存'),
    );

    final identifyButton = OutlinedButton.icon(
      key: const ValueKey('detail-inline-identify-button'),
      onPressed: onIdentify,
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        foregroundColor: Colors.white70,
        side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
      ),
      icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
      label: const Text('修正识别'),
    );

    return Wrap(
      spacing: compact ? 10 : 12,
      runSpacing: compact ? 10 : 12,
      children: [
        favoriteButton,
        if (canMarkPlayed) playedButton,
        if (onDownload != null) downloadButton,
        if (onIdentify != null) identifyButton,
      ],
    );
  }
}
