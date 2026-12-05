import 'package:embyplayer/src/app/app_routes.dart';
import 'package:embyplayer/src/app/shell/home_shell_rail.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/presentation/app_chrome.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Frosted glass top command bar containing current view heading, search, shortcuts, and account pill.
class HomeShellTopCommandBar extends StatelessWidget {
  const HomeShellTopCommandBar({
    super.key,
    required this.compact,
    required this.screenWidth,
    required this.extendedRail,
    required this.destination,
    required this.server,
    required this.account,
    required this.searchBarKey,
    required this.onAccount,
    required this.onShortcuts,
    this.isRouteTransitioning = false,
    this.backdropKey,
  });

  final bool compact;
  final double screenWidth;
  final bool extendedRail;
  final AppShellDestination destination;
  final DiscoveredServer? server;
  final AuthenticatedServer? account;
  final GlobalKey searchBarKey;
  final VoidCallback onAccount;
  final VoidCallback onShortcuts;
  final bool isRouteTransitioning;
  final BackdropKey? backdropKey;

  @override
  Widget build(BuildContext context) {
    final horizontalMargin = compact ? 0.0 : 18.0;
    final captionMargin = defaultTargetPlatform == TargetPlatform.windows
        ? AppChrome.windowControlsWidth + 10.0
        : 0.0;
    final compactSearch = compact || (extendedRail && screenWidth < 1180);
    final denseHeading = compact || screenWidth < 1080;

    return RepaintBoundary(
      child: Padding(
        key: const ValueKey('top-command-bar'),
        padding: EdgeInsets.fromLTRB(horizontalMargin, 0, captionMargin, 0),
        child: LiquidGlassShadow(
          radius: AppRadius.capsule,
          elevated: true,
          child: ClipRRect(
            borderRadius: AppRadius.borderRadius,
            child: Stack(
              children: [
                Positioned.fill(
                  child: PeekChromeBlurGate(
                    filter: AppGlass.liquidFilter(AppGlass.blurImmersive),
                    paused: isRouteTransitioning,
                    restoreFrameDelay: 1,
                    backdropGroupKey: backdropKey,
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: AppRadius.borderRadius,
                      gradient: AppGlass.liquidMeniscusGradient(elevated: true),
                    ),
                  ),
                ),
                SizedBox(
                  height: 54,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 10 : 14,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _TopDestinationHeading(
                            destination: destination,
                            dense: denseHeading,
                          ),
                        ),
                        AppRoutes.buildTopSearchBar(
                          key: searchBarKey,
                          account: account,
                          compact: compactSearch,
                        ),
                        SizedBox(width: compact ? 6 : 10),
                        if (!compact) ...[
                          Tooltip(
                            message: '键盘快捷键（? / F1）',
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: onShortcuts,
                                borderRadius: AppRadius.borderButton,
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.10),
                                    borderRadius: AppRadius.borderButton,
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.28,
                                      ),
                                      width: 1.0,
                                    ),
                                  ),
                                  child: const Center(
                                    child: Icon(
                                      Icons.keyboard_rounded,
                                      size: 18,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        _AccountStatus(
                          key: const ValueKey('top-account-status'),
                          server: server,
                          account: account,
                          compact: compact,
                          onTap: onAccount,
                        ),
                      ],
                    ),
                  ),
                ),
                const Positioned.fill(
                  child: LiquidGlassRim(radius: AppRadius.capsule),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopDestinationHeading extends StatelessWidget {
  const _TopDestinationHeading({required this.destination, this.dense = false});

  final AppShellDestination destination;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.isTest) {
      return Semantics(
        header: true,
        label: '当前页面：${destination.label}',
        excludeSemantics: true,
        child: RepaintBoundary(
          child: Row(
            key: const ValueKey('top-destination-heading'),
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.20),
                  borderRadius: AppRadius.borderButton,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.38),
                    width: 1,
                  ),
                ),
                child: Icon(
                  destination.selectedIcon,
                  size: 17,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!dense) ...[
                      const Text(
                        'CURRENT VIEW',
                        maxLines: 1,
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 1),
                    ],
                    Text(
                      destination.label,
                      key: const ValueKey('top-destination-title'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      header: true,
      label: '当前页面：${destination.label}',
      excludeSemantics: true,
      child: RepaintBoundary(
        child: Row(
          key: const ValueKey('top-destination-heading'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.20),
                borderRadius: AppRadius.borderButton,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.38),
                  width: 1,
                ),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                switchInCurve: PeekCurves.springSnap,
                switchOutCurve: Curves.easeInQuad,
                transitionBuilder: (child, animation) => ScaleTransition(
                  scale: Tween<double>(
                    begin: 0.72,
                    end: 1.0,
                  ).animate(animation),
                  child: FadeTransition(opacity: animation, child: child),
                ),
                child: Icon(
                  destination.selectedIcon,
                  key: ValueKey('top-heading-icon-${destination.label}'),
                  size: 17,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!dense) ...[
                    const Text(
                      'CURRENT VIEW',
                      maxLines: 1,
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 1),
                  ],
                  KeyedSubtree(
                    key: const ValueKey('top-destination-title'),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      switchInCurve: PeekCurves.spatialEnter,
                      switchOutCurve: Curves.easeInQuad,
                      layoutBuilder: (currentChild, previousChildren) => Stack(
                        alignment: Alignment.centerLeft,
                        children: [...previousChildren, ?currentChild],
                      ),
                      transitionBuilder: (child, animation) => SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0.0, 0.45),
                          end: Offset.zero,
                        ).animate(animation),
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                      child: Text(
                        destination.label,
                        key: ValueKey('heading-label-${destination.label}'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountStatus extends StatelessWidget {
  const _AccountStatus({
    super.key,
    required this.server,
    required this.account,
    required this.compact,
    required this.onTap,
  });

  final DiscoveredServer? server;
  final AuthenticatedServer? account;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final connected = account != null;
    final found = server != null;
    final label = connected
        ? account!.userName
        : found
        ? '${server!.kind.label} 已发现'
        : '未连接';

    return Semantics(
      button: true,
      label: '连接状态：$label。打开服务器与账户设置',
      child: Tooltip(
        message: '服务器与账户',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: AppRadius.borderRadius,
            child: Container(
              height: 36,
              padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: AppRadius.borderRadius,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.32),
                  width: 1.0,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: connected
                          ? AppColors.success.withValues(alpha: 0.25)
                          : Colors.white.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      connected ? Icons.person_rounded : Icons.dns_rounded,
                      size: 12,
                      color: connected ? AppColors.success : Colors.white,
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 8),
                    Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
