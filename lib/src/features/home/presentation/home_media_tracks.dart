import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_context_menu.dart';
import 'package:embyplayer/src/core/presentation/peek_horizontal_rail.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:embyplayer/src/core/presentation/peek_media_poster_card.dart';
import 'package:embyplayer/src/features/home/presentation/home_hero_carousel.dart';
import 'package:embyplayer/src/features/player/presentation/global_playback_coordinator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Horizontal media track section rendered on the authenticated home page.
class HomeMediaTrack extends StatelessWidget {
  const HomeMediaTrack({
    super.key,
    required this.title,
    required this.eyebrow,
    required this.items,
    required this.portrait,
    required this.compact,
    required this.railId,
    required this.libraryActionLabel,
    required this.onOpen,
    required this.onHover,
    required this.onOpenLibrary,
  });

  final String title;
  final String eyebrow;
  final List<MediaItem> items;
  final bool portrait;
  final bool compact;
  final String railId;
  final String libraryActionLabel;
  final ValueChanged<MediaItem> onOpen;
  final ValueChanged<MediaItem> onHover;
  final VoidCallback onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    final width = portrait
        ? (compact ? 142.0 : 170.0)
        : (compact ? 244.0 : 294.0);
    final height = portrait
        ? (compact ? 264.0 : 316.0)
        : (compact ? 196.0 : 224.0);
    final accent = portrait ? null : AppColors.spotlight;
    return VisionLiquidGlassPanel(
      radius: AppRadius.value,
      hasBackdropBlur: false,
      blur: AppGlass.blurPanel,
      pauseBlurDuringTransition: true,
      tint: AppColors.canvas.withValues(alpha: 0.14),
      topAlpha: 0.22,
      bottomAlpha: 0.12,
      borderAlpha: 0.32,
      accentColor: accent,
      padding: EdgeInsets.all(compact ? 16 : 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      eyebrow,
                      style: TextStyle(
                        color: portrait
                            ? AppColors.textTertiary
                            : AppColors.spotlight.withValues(alpha: 0.88),
                        fontFamily: 'Cascadia Mono',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _HomeTrackActionPill(
                label: libraryActionLabel,
                accentColor: accent,
                onPressed: onOpenLibrary,
              ),
            ],
          ),
          const SizedBox(height: 16),
          PeekHorizontalRail(
            railId: 'home-track-$railId',
            semanticLabel: title,
            height: height,
            itemCount: items.length,
            itemExtent: width,
            itemBuilder: (context, index) => _HomeMediaCard(
              item: items[index],
              portrait: portrait,
              onOpen: () => onOpen(items[index]),
              onHover: () => onHover(items[index]),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeTrackActionPill extends StatefulWidget {
  const _HomeTrackActionPill({
    required this.label,
    required this.onPressed,
    this.accentColor,
  });

  final String label;
  final VoidCallback onPressed;
  final Color? accentColor;

  @override
  State<_HomeTrackActionPill> createState() => _HomeTrackActionPillState();
}

class _HomeTrackActionPillState extends State<_HomeTrackActionPill> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final borderRadius = AppRadius.borderCapsule;
    final foreground = _hovered && widget.accentColor != null
        ? AppColors.spotlightLight
        : AppColors.textPrimary;
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1.0,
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
                        tint: Colors.white.withValues(
                          alpha: _hovered ? 0.14 : 0.07,
                        ),
                        selected: _hovered && widget.accentColor != null,
                        intensity: _hovered ? 0.95 : 0.72,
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
                    splashColor: (widget.accentColor ?? Colors.white)
                        .withValues(alpha: 0.14),
                    highlightColor: Colors.transparent,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: foreground,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 14,
                            color: widget.accentColor != null
                                ? AppColors.spotlightLight
                                : AppColors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: LiquidGlassRim(
                    borderRadius: borderRadius,
                    intensity: _hovered ? 0.95 : 0.72,
                    accentColor: widget.accentColor,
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

class _HomeMediaCard extends ConsumerWidget {
  const _HomeMediaCard({
    required this.item,
    required this.portrait,
    required this.onOpen,
    required this.onHover,
  });

  final MediaItem item;
  final bool portrait;
  final VoidCallback onOpen;
  final VoidCallback onHover;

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
    return PeekMediaPosterCard(
      item: item,
      semanticLabel: '${item.name}，${item.kind.label}',
      subtitle: formatHomeMediaMetadata(item),
      progress: progress,
      onTap: onOpen,
      onHover: onHover,
      topRightOverlay: item.played ? const PeekPlayedBadge() : null,
      artwork: _CardArtwork(item: item, portrait: portrait),
      contextMenuItems: (context) => [
        PeekContextMenuItem(
          id: 'open',
          label: '查看详情',
          icon: Icons.info_outline_rounded,
          onTap: onOpen,
        ),
      ],
    );
  }
}

class _CardArtwork extends StatelessWidget {
  const _CardArtwork({required this.item, required this.portrait});

  final MediaItem item;
  final bool portrait;

  @override
  Widget build(BuildContext context) {
    final uri = portrait ? item.imageUri : item.backdropUri ?? item.imageUri;
    return PeekMediaImage(
      uri: uri,
      headers: item.imageHeaders,
      kind: item.kind == MediaItemKind.episode
          ? PeekMediaImageKind.episode
          : portrait
          ? PeekMediaImageKind.poster
          : PeekMediaImageKind.backdrop,
      memCacheWidth: portrait ? 320 : 520,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      budgeted: true,
      fit: BoxFit.cover,
    );
  }
}

/// Empty/error hero placeholder displayed when no featured items are loaded.
class HomeEmptyHero extends StatelessWidget {
  const HomeEmptyHero({
    super.key,
    required this.error,
    required this.onOpenLibrary,
    required this.onRetry,
  });

  final String? error;
  final VoidCallback onOpenLibrary;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return VisionLiquidGlassPanel(
      radius: AppRadius.value,
      hasBackdropBlur: false,
      padding: const EdgeInsets.all(32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 280),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              error == null
                  ? Icons.video_library_rounded
                  : Icons.cloud_off_rounded,
              size: 42,
              color: Colors.white70,
            ),
            const SizedBox(height: 16),
            Text(
              error == null ? '片库已经准备好' : '首页内容暂时无法读取',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(color: Colors.white),
            ),
            const SizedBox(height: 8),
            Text(
              error ?? '播放过的内容和最近添加项目会出现在这里。',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                if (error != null)
                  OutlinedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('重新读取'),
                  ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    shape: AppRadius.shape,
                  ),
                  onPressed: onOpenLibrary,
                  icon: const Icon(Icons.video_library_rounded),
                  label: const Text('打开媒体库'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Inline section error notice with a retry action on the authenticated home page.
class HomeSectionNotice extends StatelessWidget {
  const HomeSectionNotice({
    super.key,
    this.title,
    required this.message,
    required this.onRetry,
  });

  final String? title;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return VisionLiquidGlassPanel(
      radius: AppRadius.value,
      hasBackdropBlur: false,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: Colors.white70,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title == null ? message : '$title：$message',
              style: const TextStyle(color: Colors.white),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

/// Skeleton loading placeholder for the home hero carousel.
class HomeHeroSkeleton extends StatelessWidget {
  const HomeHeroSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('home-hero-loading'),
      height: 430,
      decoration: AppGlass.decoration(radius: AppRadius.value, elevated: true),
      alignment: Alignment.bottomLeft,
      padding: const EdgeInsets.all(36),
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SkeletonBar(width: 110, height: 10),
          SizedBox(height: 16),
          _SkeletonBar(width: double.infinity, height: 38),
          SizedBox(height: 14),
          _SkeletonBar(width: 220, height: 12),
          SizedBox(height: 24),
          _SkeletonBar(width: 130, height: 44),
        ],
      ),
    );
  }
}

/// Skeleton loading placeholder for home media tracks.
class HomeTracksSkeleton extends StatelessWidget {
  const HomeTracksSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SkeletonBar(width: 180, height: 22),
        const SizedBox(height: 16),
        SizedBox(
          height: 170,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: 4,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (_, _) => Container(
              width: 260,
              decoration: AppGlass.decoration(radius: AppRadius.value),
            ),
          ),
        ),
      ],
    );
  }
}

class _SkeletonBar extends StatelessWidget {
  const _SkeletonBar({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: AppRadius.borderRadius,
      ),
    );
  }
}

/// Formats card subtitle metadata for home track items.
String formatHomeMediaMetadata(MediaItem item) {
  final values = <String>[
    if (item.seriesName != null) item.seriesName!,
    if (item.parentIndexNumber != null || item.indexNumber != null)
      'S${(item.parentIndexNumber ?? 0).toString().padLeft(2, '0')}'
          'E${(item.indexNumber ?? 0).toString().padLeft(2, '0')}',
    if (item.productionYear != null) '${item.productionYear}',
    if (item.runTime != null && item.runTime!.inMinutes > 0)
      '${item.runTime!.inMinutes} 分钟',
    if (item.seriesName == null) item.kind.label,
  ];
  return values.join(' · ');
}
