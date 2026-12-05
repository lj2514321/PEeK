import 'package:embyplayer/src/core/presentation/app_chrome.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:flutter/material.dart';

/// Shared horizontal content insets across main tabs and sub-pages.
abstract final class PeekPageSpacing {
  /// Returns responsive horizontal page padding (`32` desktop, `20` compact).
  static double horizontal(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return width < 720 ? 20.0 : 32.0;
  }

  /// Standard page header outer padding.
  static EdgeInsets headerPadding(BuildContext context, {double bottom = 20}) {
    final h = horizontal(context);
    return EdgeInsets.fromLTRB(
      h,
      24 + ShellChromeInsets.topOf(context),
      h,
      bottom,
    );
  }
}

/// Standardized page header shared by top-level tabs and collection pages.
///
/// Enforces a single visual hierarchy: optional `48×48` spotlight icon badge,
/// `Cascadia Mono` eyebrow label, `headlineMedium` title, `bodyMedium`
/// subtitle, and an optional trailing action widget.
class PeekPageHeader extends StatelessWidget {
  const PeekPageHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.eyebrowColor,
    this.subtitle,
    this.leadingIcon,
    this.leadingColor = AppColors.spotlight,
    this.trailing,
    this.compact = false,
  });

  final String title;
  final String? eyebrow;
  final Color? eyebrowColor;
  final String? subtitle;
  final IconData? leadingIcon;
  final Color leadingColor;
  final Widget? trailing;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final eyebrowStyle = eyebrowColor == null
        ? textTheme.labelSmall
        : textTheme.labelSmall?.copyWith(color: eyebrowColor);

    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eyebrow != null) ...[
          Text(eyebrow!, style: eyebrowStyle),
          const SizedBox(height: 6),
        ],
        Text(title, style: textTheme.headlineMedium),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle!,
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );

    final mainRow = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (leadingIcon != null) ...[
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: leadingColor.withValues(alpha: 0.14),
              borderRadius: AppRadius.borderCard,
            ),
            child: Icon(leadingIcon, color: leadingColor, size: 24),
          ),
          const SizedBox(width: 16),
        ],
        Expanded(child: copy),
        if (!compact && trailing != null) ...[
          const SizedBox(width: 16),
          trailing!,
        ],
      ],
    );

    if (compact && trailing != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          mainRow,
          const SizedBox(height: 16),
          Align(alignment: Alignment.centerRight, child: trailing!),
        ],
      );
    }

    return mainRow;
  }
}
