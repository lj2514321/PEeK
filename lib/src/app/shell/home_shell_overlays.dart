import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_keycap_badge.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:flutter/material.dart';

/// Compact bottom navigation bar displayed on narrow viewports in [HomeShell].
class HomeShellCompactBottomNav extends StatelessWidget {
  const HomeShellCompactBottomNav({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.onOpenMore,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback onOpenMore;

  @override
  Widget build(BuildContext context) {
    // 4 primary destinations (0: 首页, 1: 媒体库, 2: 收藏, 4: 演员) + 5th tab: 更多 (3, 5, 6)
    final int navBarIndex;
    switch (selectedIndex) {
      case 0:
        navBarIndex = 0;
        break;
      case 1:
        navBarIndex = 1;
        break;
      case 2:
        navBarIndex = 2;
        break;
      case 4:
        navBarIndex = 3;
        break;
      default:
        navBarIndex = 4;
        break;
    }

    final isMoreActive = navBarIndex == 4;
    final moreLabel = isMoreActive
        ? switch (selectedIndex) {
            3 => '设置',
            5 => '仪表盘',
            6 => '下载',
            _ => '更多',
          }
        : '更多';

    final moreIcon = isMoreActive
        ? switch (selectedIndex) {
            3 => Icons.tune_rounded,
            5 => Icons.analytics_rounded,
            6 => Icons.downloading_rounded,
            _ => Icons.widgets_rounded,
          }
        : Icons.widgets_rounded;

    return VisionGlassCapsuleIsland(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: NavigationBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        selectedIndex: navBarIndex,
        onDestinationSelected: (index) {
          switch (index) {
            case 0:
              onDestinationSelected(0);
              break;
            case 1:
              onDestinationSelected(1);
              break;
            case 2:
              onDestinationSelected(2);
              break;
            case 3:
              onDestinationSelected(4); // 演员
              break;
            case 4:
              onOpenMore();
              break;
          }
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_rounded),
            selectedIcon: Icon(Icons.home_rounded),
            label: '首页',
          ),
          const NavigationDestination(
            icon: Icon(Icons.video_library_rounded),
            selectedIcon: Icon(Icons.video_library_rounded),
            label: '媒体库',
          ),
          const NavigationDestination(
            icon: Icon(Icons.favorite_border_rounded),
            selectedIcon: Icon(Icons.favorite_rounded),
            label: '收藏',
          ),
          const NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            selectedIcon: Icon(Icons.people_rounded),
            label: '演员',
          ),
          NavigationDestination(
            icon: Icon(moreIcon),
            selectedIcon: Icon(moreIcon),
            label: moreLabel,
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet exposing secondary shell destinations and keyboard shortcuts.
class MoreDestinationsSheet extends StatelessWidget {
  const MoreDestinationsSheet({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
    required this.onShortcuts,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onShortcuts;

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        index: 5,
        title: '播放仪表盘',
        subtitle: '观影统计、时段偏好与播放分析',
        icon: Icons.analytics_rounded,
      ),
      (
        index: 6,
        title: '下载管理',
        subtitle: '离线媒体、缓存文件与下载任务',
        icon: Icons.downloading_rounded,
      ),
      (
        index: 3,
        title: '设置与账户',
        subtitle: '媒体服务器、解码模式与画质偏好',
        icon: Icons.tune_rounded,
      ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      child: GlassSheet(
        borderRadius: AppRadius.borderStage,
        radius: AppRadius.stage,
        blur: AppGlass.blurPanel,
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Icons.widgets_rounded,
                  size: 20,
                  color: Colors.white,
                ),
                const SizedBox(width: 8),
                const Text(
                  '功能与管理',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  color: Colors.white60,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final item in items) ...[
              _MoreSheetTile(
                title: item.title,
                subtitle: item.subtitle,
                icon: item.icon,
                selected: selectedIndex == item.index,
                onTap: () => onSelect(item.index),
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 4),
            _MoreSheetTile(
              title: '键盘快捷键速查',
              subtitle: '查看全局桌面加速器与按键操作',
              icon: Icons.keyboard_rounded,
              selected: false,
              onTap: onShortcuts,
            ),
          ],
        ),
      ),
    );
  }
}

class _MoreSheetTile extends StatelessWidget {
  const _MoreSheetTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: AppRadius.borderCard,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.borderCard,
        hoverColor: Colors.white.withValues(alpha: 0.08),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? Colors.white.withValues(alpha: 0.16)
                : Colors.white.withValues(alpha: 0.06),
            borderRadius: AppRadius.borderCard,
            border: Border.all(
              color: selected
                  ? Colors.white.withValues(alpha: 0.48)
                  : Colors.white.withValues(alpha: 0.16),
              width: 1.1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.22)
                      : Colors.white.withValues(alpha: 0.10),
                  borderRadius: AppRadius.borderInput,
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: selected ? Colors.white : Colors.white70,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.60),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: Colors.white.withValues(alpha: 0.40),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Modal quick-reference sheet showing global and playback keyboard shortcuts.
class KeyboardShortcutsDialog extends StatelessWidget {
  const KeyboardShortcutsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final sections = [
      (
        title: '页面与导航',
        icon: Icons.explore_rounded,
        shortcuts: [
          ('Ctrl + 1', '前往「首页」'),
          ('Ctrl + 2', '前往「媒体库」'),
          ('Ctrl + 3', '前往「我的收藏」'),
          ('Ctrl + 4', '前往「设置与账户」'),
          ('Ctrl + 5', '前往「演员与人物」'),
          ('Ctrl + 6', '前往「播放仪表盘」'),
          ('Ctrl + 7', '前往「下载管理」'),
        ],
      ),
      (
        title: '视图与界面',
        icon: Icons.desktop_windows_rounded,
        shortcuts: [
          ('Ctrl + B', '展开 / 收起侧边栏'),
          ('Ctrl + K', '聚焦全局搜索栏'),
          ('?  /  F1', '打开快捷键速查中心'),
          ('Esc', '关闭浮层 / 返回上一层'),
          ('鼠标侧键', '全局快速后退'),
          ('双击顶栏', '当前列表快速置顶'),
        ],
      ),
      (
        title: '播放器快捷控制',
        icon: Icons.play_circle_outline_rounded,
        shortcuts: [
          ('空格 (Space)', '播放 / 暂停'),
          ('←  /  →', '快退 10 秒 / 快进 10 秒'),
          ('↑  /  ↓', '增加音量 / 减少音量'),
          ('F', '切换全屏模式'),
          ('长按 →', '触发 3 倍速高速快进'),
          ('M', '快速静音 / 取消静音'),
        ],
      ),
    ];

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: GlassSheet(
            borderRadius: AppRadius.borderStage,
            radius: AppRadius.stage,
            blur: AppGlass.blurPanel,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(26, 22, 26, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: AppRadius.borderInput,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.30),
                            width: 1.0,
                          ),
                        ),
                        child: const Icon(
                          Icons.keyboard_rounded,
                          size: 20,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PEeK 键盘操作与快捷键速查',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            '支持全局按键直达与快速流体控制',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: '关闭（Esc）',
                        icon: const Icon(Icons.close_rounded),
                        color: Colors.white70,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Flexible(
                    child: PeekSmoothScroll(
                      child: SingleChildScrollView(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final singleCol = constraints.maxWidth < 620;
                            return Wrap(
                              spacing: 18,
                              runSpacing: 18,
                              children: [
                                for (final section in sections)
                                  SizedBox(
                                    width: singleCol
                                        ? constraints.maxWidth
                                        : (constraints.maxWidth - 18) / 2,
                                    child: Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.05,
                                        ),
                                        borderRadius: AppRadius.borderCard,
                                        border: Border.all(
                                          color: Colors.white.withValues(
                                            alpha: 0.14,
                                          ),
                                          width: 1.0,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Icon(
                                                section.icon,
                                                size: 16,
                                                color: AppColors.accentBlue,
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                section.title,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          for (final item
                                              in section.shortcuts) ...[
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 4.5,
                                                  ),
                                              child: Row(
                                                children: [
                                                  PeekKeycapBadge(item.$1),
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                    child: Text(
                                                      item.$2,
                                                      style: const TextStyle(
                                                        fontSize: 12.5,
                                                        color: Colors.white70,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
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

/// Inline status banner shown when connectivity to the media server drops.
class OfflineStatusBanner extends StatelessWidget {
  const OfflineStatusBanner({
    super.key,
    required this.serverName,
    required this.isReconnecting,
    required this.onRetry,
    required this.onDismiss,
  });

  final String serverName;
  final bool isReconnecting;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('server-offline-banner'),
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.warningAmber.withValues(alpha: 0.14),
        borderRadius: AppRadius.borderInput,
        border: Border.all(
          color: AppColors.warningAmber.withValues(alpha: 0.38),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.warningAmber.withValues(alpha: 0.12),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.warningAmber.withValues(alpha: 0.22),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.wifi_off_rounded,
              size: 15,
              color: AppColors.warningAmberLight,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '与媒体服务器「$serverName」连接中断，当前展示离线缓存内容',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 12),
          if (isReconnecting)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.warningAmberLight,
              ),
            )
          else
            TextButton.icon(
              key: const ValueKey('server-offline-retry-btn'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.warningAmberLight,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 14),
              label: const Text('立即重试', style: TextStyle(fontSize: 12)),
            ),
          const SizedBox(width: 6),
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: AppRadius.borderInput,
              onTap: onDismiss,
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: Colors.white60,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
