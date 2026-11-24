import 'dart:ui';

import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_border_beam.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

class PlaybackTimeline {
  const PlaybackTimeline({
    required this.position,
    required this.duration,
    required this.buffer,
  });

  final Duration position;
  final Duration duration;
  final Duration buffer;

  @override
  bool operator ==(Object other) {
    return other is PlaybackTimeline &&
        other.position == position &&
        other.duration == duration &&
        other.buffer == buffer;
  }

  @override
  int get hashCode => Object.hash(position, duration, buffer);
}

class PlaybackErrorCard extends StatelessWidget {
  const PlaybackErrorCard({
    super.key,
    required this.message,
    required this.onBack,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onBack;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      radius: 20,
      blur: AppGlass.blurPanel,
      tint: AppColors.glassStrong,
      elevated: true,
      padding: const EdgeInsets.all(28),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: AppColors.error),
            const SizedBox(height: 14),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton(onPressed: onDismiss, child: const Text('关闭提示')),
                FilledButton(onPressed: onBack, child: const Text('返回详情')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class SpeedPlaybackIndicator extends StatelessWidget {
  const SpeedPlaybackIndicator({
    super.key,
    required this.forward,
    this.speed = 2.0,
  });

  final bool forward;
  final double speed;

  @override
  Widget build(BuildContext context) {
    final themeColor = forward ? AppColors.spotlight : AppColors.cyan;

    final indicator = ClipRRect(
      borderRadius: AppRadius.borderCapsule,
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: AppGlass.blurVeil,
          sigmaY: AppGlass.blurVeil,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.42),
            borderRadius: AppRadius.borderCapsule,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.16),
                Colors.white.withValues(alpha: 0.04),
                Colors.black.withValues(alpha: 0.38),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.22),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: themeColor.withValues(alpha: 0.22),
                blurRadius: 18,
                spreadRadius: 1,
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                forward
                    ? Icons.fast_forward_rounded
                    : Icons.fast_rewind_rounded,
                color: themeColor,
                size: 15,
              ),
              const SizedBox(width: 6),
              Text(
                forward ? '${speed.toStringAsFixed(1)}X 倍速播放中' : '快速倒退中',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (AppMotion.isTest) return indicator;
    final beamed = PeekBorderBeam(
      borderRadius: AppRadius.borderCapsule,
      beamColor: themeColor,
      secondaryColor: forward ? AppColors.spotlightLight : AppColors.cyanLight,
      duration: const Duration(seconds: 3),
      child: indicator,
    );
    return beamed
        .animate()
        .fadeIn(duration: const Duration(milliseconds: 140))
        .slideY(
          begin: -0.12,
          end: 0,
          duration: const Duration(milliseconds: 160),
          curve: PeekCurves.spatialEnter,
        );
  }
}
