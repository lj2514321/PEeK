import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:flutter/material.dart';

/// Translucent VisionOS glass stage surface for centered modal dialogs.
///
/// Distinct from [GlassSheet] (which rounds only the top corners for bottom
/// sheets), this surface applies full [AppRadius.borderStage] corners, optical
/// backdrop blur, and subtle rim highlight.
class PeekGlassDialogSurface extends StatelessWidget {
  const PeekGlassDialogSurface({
    super.key,
    required this.child,
    this.maxWidth = 560,
    this.maxHeight,
    this.padding,
    this.blur = AppGlass.blurPanel,
    this.glowColor,
    this.borderOpacity = 0.28,
  });

  final Widget child;
  final double maxWidth;
  final double? maxHeight;
  final EdgeInsetsGeometry? padding;
  final double blur;
  final Color? glowColor;
  final double borderOpacity;

  @override
  Widget build(BuildContext context) {
    final content = padding == null
        ? child
        : Padding(padding: padding!, child: child);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: maxWidth,
        maxHeight: maxHeight ?? double.infinity,
      ),
      child: LiquidGlassShadow(
        radius: AppRadius.stage,
        elevated: true,
        glowColor: glowColor,
        child: ClipRRect(
          borderRadius: AppRadius.borderStage,
          child: Stack(
            children: [
              if (blur > 0)
                Positioned.fill(
                  child: BackdropFilter(
                    filter: AppGlass.liquidFilter(blur),
                    child: const SizedBox.expand(),
                  ),
                ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: AppRadius.borderStage,
                    gradient: AppGlass.liquidMeniscusGradient(
                      tint: AppColors.canvas.withValues(alpha: 0.24),
                      elevated: true,
                    ),
                  ),
                ),
              ),
              content,
              Positioned.fill(
                child: LiquidGlassRim(
                  radius: AppRadius.stage,
                  intensity: (borderOpacity / 0.32).clamp(0.4, 1.2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Centered transparent [Dialog] backed by [PeekGlassDialogSurface].
class PeekGlassDialog extends StatelessWidget {
  const PeekGlassDialog({
    super.key,
    required this.child,
    this.maxWidth = 560,
    this.maxHeight,
    this.padding,
    this.insetPadding = const EdgeInsets.all(24),
    this.blur = 24.0,
    this.glowColor,
    this.borderOpacity = 0.28,
  });

  final Widget child;
  final double maxWidth;
  final double? maxHeight;
  final EdgeInsetsGeometry? padding;
  final EdgeInsets insetPadding;
  final double blur;
  final Color? glowColor;
  final double borderOpacity;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: insetPadding,
      child: PeekGlassDialogSurface(
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        padding: padding,
        blur: blur,
        glowColor: glowColor,
        borderOpacity: borderOpacity,
        child: child,
      ),
    );
  }
}

/// Standard header row for [PeekGlassDialogSurface] modals.
class PeekGlassDialogHeader extends StatelessWidget {
  const PeekGlassDialogHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.accentColor = AppColors.spotlight,
    this.onClose,
    this.padding = const EdgeInsets.fromLTRB(24, 20, 20, 16),
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color accentColor;
  final VoidCallback? onClose;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.16),
              borderRadius: AppRadius.borderInput,
            ),
            child: Icon(icon, color: accentColor, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onClose != null)
            IconButton(
              tooltip: '关闭',
              onPressed: onClose,
              icon: const Icon(
                Icons.close_rounded,
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}
