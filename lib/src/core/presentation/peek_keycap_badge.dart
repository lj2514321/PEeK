import 'package:flutter/material.dart';

/// Tactile keycap badge representing a physical keyboard shortcut.
///
/// Styled with translucent frosted glass, continuous subtle border,
/// Cascadia Mono typeface, and a soft physical key drop shadow.
class PeekKeycapBadge extends StatelessWidget {
  const PeekKeycapBadge(
    this.keyText, {
    super.key,
    this.fontSize = 10.5,
    this.padding = const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
  });

  final String keyText;
  final double fontSize;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5.5),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.35),
          width: 0.9,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            offset: const Offset(0, 1.5),
            blurRadius: 2,
          ),
        ],
      ),
      child: Text(
        keyText,
        style: TextStyle(
          fontFamily: 'Cascadia Mono',
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          letterSpacing: 0.3,
          height: 1.1,
        ),
      ),
    );
  }
}

/// VisionOS-styled frosted glass tooltip with keycap shortcut badge support.
///
/// If [shortcut] is not explicitly specified, automatically extracts trailing
/// shortcut strings formatted in parentheses like `'播放（Space）'` or `'全屏 (F)'`.
class PeekKeycapTooltip extends StatelessWidget {
  const PeekKeycapTooltip({
    super.key,
    required this.message,
    this.shortcut,
    required this.child,
    this.waitDuration = const Duration(milliseconds: 350),
  });

  final String message;
  final String? shortcut;
  final Widget child;
  final Duration waitDuration;

  static final RegExp _shortcutRegex = RegExp(
    r'^(.*?)[（\(]([A-Za-z0-9+←→\s]+)[）\)]$',
  );

  @override
  Widget build(BuildContext context) {
    String cleanMessage = message;
    String? effectiveShortcut = shortcut;

    if (effectiveShortcut == null || effectiveShortcut.isEmpty) {
      final match = _shortcutRegex.firstMatch(message.trim());
      if (match != null) {
        final extractedClean = match.group(1)?.trim();
        final extractedKey = match.group(2)?.trim();
        if (extractedClean != null &&
            extractedClean.isNotEmpty &&
            extractedKey != null &&
            extractedKey.isNotEmpty) {
          cleanMessage = extractedClean;
          effectiveShortcut = extractedKey;
        }
      }
    }

    final hasShortcut =
        effectiveShortcut != null && effectiveShortcut.isNotEmpty;

    return Tooltip(
      message: hasShortcut ? null : message,
      waitDuration: waitDuration,
      decoration: BoxDecoration(
        color: const Color(0xE8181A22),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      richMessage: hasShortcut
          ? TextSpan(
              style: const TextStyle(
                fontSize: 12,
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
              children: [
                TextSpan(text: cleanMessage),
                const WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: SizedBox(width: 8),
                ),
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: PeekKeycapBadge(effectiveShortcut),
                ),
              ],
            )
          : null,
      child: child,
    );
  }
}
