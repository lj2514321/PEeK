import 'package:embyplayer/src/core/presentation/app_chrome.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Unified floating top navigation bar for pushed secondary pages.
///
/// Aligns strictly with Windows [_WindowControls] (`height: 54`, flush top,
/// reserving `AppChrome.windowControlsWidth + 10` on the right) and smoothly
/// materializes a frosted glass capsule + title once the page scrolls.
class PeekSubpageTopBar extends StatelessWidget {
  const PeekSubpageTopBar({
    super.key,
    required this.title,
    required this.onBack,
    this.showGlass = false,
    this.alwaysShowGlass = false,
    this.trailing,
    this.backButtonKey,
  });

  final String title;
  final VoidCallback onBack;
  final bool showGlass;
  final bool alwaysShowGlass;
  final Widget? trailing;
  final Key? backButtonKey;

  @override
  Widget build(BuildContext context) {
    final rightMargin = defaultTargetPlatform == TargetPlatform.windows
        ? AppChrome.windowControlsWidth + 10.0
        : 16.0;
    final reveal = alwaysShowGlass || showGlass;

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(0, 0, rightMargin, 0),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: reveal ? 1.0 : 0.0),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) {
            final barContent = Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onBack,
                    child: SizedBox(
                      height: AppChrome.windowControlsHeight,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Center(
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(
                                alpha: 0.14 + (0.06 * (1 - t)),
                              ),
                              borderRadius: AppRadius.borderRadius,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.30),
                                width: 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: 0.28 * (1 - t),
                                  ),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: IconButton(
                              key: backButtonKey,
                              tooltip: '返回',
                              padding: EdgeInsets.zero,
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                              onPressed: onBack,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: IgnorePointer(
                      ignoring: t <= 0.05,
                      child: Opacity(
                        opacity: t,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: Colors.white,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 10),
                    IgnorePointer(
                      ignoring: t <= 0.05,
                      child: Opacity(opacity: t, child: trailing!),
                    ),
                  ],
                ],
              ),
            );

            final glassBackdrop = RepaintBoundary(
              child: LiquidGlassShadow(
                radius: AppRadius.capsule,
                elevated: true,
                intensity: 1.0,
                child: ClipRRect(
                  borderRadius: AppRadius.borderRadius,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned.fill(
                        child: PeekChromeBlurGate(
                          filter: AppGlass.liquidFilter(AppGlass.blurPanel),
                          paused: t < 0.995,
                          restoreFrameDelay: 1,
                        ),
                      ),
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: AppRadius.borderRadius,
                            gradient: AppGlass.liquidMeniscusGradient(
                              elevated: true,
                            ),
                          ),
                        ),
                      ),
                      const Positioned.fill(
                        child: LiquidGlassRim(
                          radius: AppRadius.capsule,
                          intensity: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );

            return SizedBox(
              height: AppChrome.windowControlsHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (t > 0.01)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: t >= 0.999
                            ? glassBackdrop
                            : Opacity(opacity: t, child: glassBackdrop),
                      ),
                    ),
                  barContent,
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
