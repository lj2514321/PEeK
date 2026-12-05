import 'dart:math' as math;

import 'package:embyplayer/src/core/presentation/app_chrome.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:flutter/material.dart';

class ConnectionHomePage extends StatelessWidget {
  const ConnectionHomePage({
    super.key,
    required this.server,
    required this.account,
    required this.onAddServer,
    required this.onLogin,
    required this.onOpenLibrary,
  });

  final DiscoveredServer? server;
  final AuthenticatedServer? account;
  final VoidCallback onAddServer;
  final VoidCallback onLogin;
  final VoidCallback onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    final topInset = ShellChromeInsets.topOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final leftPadding = constraints.maxWidth < 720 ? 0.0 : 32.0;
        return PeekSmoothScroll(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(leftPadding, 32 + topInset, 0, 0),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1280),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HeroStage(
                      server: server,
                      account: account,
                      onAddServer: onAddServer,
                      onLogin: onLogin,
                      onOpenLibrary: onOpenLibrary,
                    ),
                    const SizedBox(height: 24),
                    _StatusGrid(server: server, account: account),
                    const SizedBox(height: 28),
                    const _CapabilityStrip(),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HeroStage extends StatelessWidget {
  const _HeroStage({
    required this.server,
    required this.account,
    required this.onAddServer,
    required this.onLogin,
    required this.onOpenLibrary,
  });

  final DiscoveredServer? server;
  final AuthenticatedServer? account;
  final VoidCallback onAddServer;
  final VoidCallback onLogin;
  final VoidCallback onOpenLibrary;

  int get progress => account != null ? 3 : (server != null ? 1 : 0);

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 430),
      decoration: AppGlass.decoration(radius: 24, elevated: true),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _StageBackdropPainter())),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 900;
              final copy = _HeroCopy(
                server: server,
                account: account,
                onAddServer: onAddServer,
                onLogin: onLogin,
                onOpenLibrary: onOpenLibrary,
              );
              final route = _PlaybackRouteVisual(
                progress: progress,
                server: server,
              );

              if (stacked) {
                return Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      copy,
                      const SizedBox(height: 28),
                      SizedBox(height: 330, child: route),
                    ],
                  ),
                );
              }

              return Padding(
                padding: const EdgeInsets.all(48),
                child: Row(
                  children: [
                    Expanded(flex: 58, child: copy),
                    const SizedBox(width: 44),
                    Expanded(flex: 42, child: route),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HeroCopy extends StatelessWidget {
  const _HeroCopy({
    required this.server,
    required this.account,
    required this.onAddServer,
    required this.onLogin,
    required this.onOpenLibrary,
  });

  final DiscoveredServer? server;
  final AuthenticatedServer? account;
  final VoidCallback onAddServer;
  final VoidCallback onLogin;
  final VoidCallback onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    final found = server != null;
    final authenticated = account != null;

    final eyebrow = authenticated
        ? '${server!.kind.label.toUpperCase()}  ·  SIGNED IN'
        : found
        ? '${server!.kind.label.toUpperCase()}  ·  SERVER FOUND'
        : 'PRIVATE CINEMA  ·  LOCAL FIRST';
    final title = authenticated
        ? '${account!.userName}，\n片单正在等你。'
        : found
        ? '片库已就位，\n只差一次登录。'
        : '让你的片库，\n拥有开场时刻。';
    final description = authenticated
        ? '已安全连接 ${server!.name}。下一步进入媒体库，继续上次未看完的故事。'
        : found
        ? '已识别 ${server!.kind.label} ${server!.version}。登录后即可读取媒体库与播放进度。'
        : '连接 Jellyfin 或 Emby，把分散的影片、字幕、音轨与观看进度，收进一个安静而专注的桌面空间。';

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 18,
              height: 2,
              color: authenticated ? AppColors.success : AppColors.spotlight,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                eyebrow,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: authenticated
                      ? AppColors.success
                      : AppColors.spotlight,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.displayLarge),
        ),
        const SizedBox(height: 20),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Text(
            description,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
        const SizedBox(height: 30),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: authenticated
                  ? onOpenLibrary
                  : found
                  ? onLogin
                  : onAddServer,
              icon: Icon(
                authenticated
                    ? Icons.video_library_rounded
                    : found
                    ? Icons.login_rounded
                    : Icons.add_link_rounded,
              ),
              label: Text(
                authenticated
                    ? '打开媒体库'
                    : found
                    ? '登录到服务器'
                    : '添加媒体服务器',
              ),
            ),
            if (found && !authenticated)
              OutlinedButton.icon(
                onPressed: onAddServer,
                icon: const Icon(Icons.swap_horiz_rounded),
                label: const Text('更换服务器'),
              ),
          ],
        ),
        const SizedBox(height: 26),
        const Wrap(
          spacing: 18,
          runSpacing: 10,
          children: [
            _QuietFeature(icon: Icons.hd_rounded, label: '原码优先'),
            _QuietFeature(icon: Icons.subtitles_rounded, label: '多音轨字幕'),
            _QuietFeature(icon: Icons.sync_rounded, label: '进度同步'),
          ],
        ),
      ],
    );
  }
}

class _QuietFeature extends StatelessWidget {
  const _QuietFeature({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: AppColors.textTertiary),
        const SizedBox(width: 7),
        Text(
          label,
          style: const TextStyle(color: AppColors.textTertiary, fontSize: 12),
        ),
      ],
    );
  }
}

class _PlaybackRouteVisual extends StatelessWidget {
  const _PlaybackRouteVisual({required this.progress, required this.server});

  final int progress;
  final DiscoveredServer? server;

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.responsive(context, AppMotion.standard);
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
      decoration: AppGlass.decoration(radius: 20, tint: AppColors.glassSurface),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PLAYBACK ROUTE',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      progress == 3 ? '播放链路已建立' : '建立你的播放链路',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
              _ProgressCounter(value: '$progress / 3'),
            ],
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              _RouteNode(
                icon: Icons.dns_rounded,
                code: 'SERVER',
                label: server?.kind.label ?? '媒体服务',
                active: progress >= 1,
                completed: progress > 1,
              ),
              _RouteConnector(active: progress >= 2, duration: duration),
              _RouteNode(
                icon: Icons.shield_rounded,
                code: 'AUTH',
                label: '安全登录',
                active: progress >= 2,
                completed: progress > 2,
              ),
              _RouteConnector(active: progress >= 3, duration: duration),
              _RouteNode(
                icon: Icons.play_circle_rounded,
                code: 'PLAY',
                label: 'libmpv',
                active: progress >= 3,
                completed: false,
              ),
            ],
          ),
          const SizedBox(height: 28),
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: AppColors.surfaceLow,
              borderRadius: AppRadius.borderInput,
            ),
            child: Row(
              children: [
                Icon(
                  progress == 3
                      ? Icons.check_circle_rounded
                      : Icons.info_outline_rounded,
                  size: 18,
                  color: progress == 3
                      ? AppColors.success
                      : AppColors.textTertiary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    progress == 3
                        ? '凭据已加密保存，播放器可以请求媒体源。'
                        : progress == 1
                        ? '服务器已发现，登录后完成播放链路。'
                        : '从发现服务器开始，约需一分钟。',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressCounter extends StatelessWidget {
  const _ProgressCounter({required this.value});

  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: AppRadius.borderCard,
      ),
      child: Text(
        value,
        style: const TextStyle(
          fontFamily: 'Cascadia Mono',
          fontSize: 11,
          color: AppColors.spotlight,
        ),
      ),
    );
  }
}

class _RouteNode extends StatelessWidget {
  const _RouteNode({
    required this.icon,
    required this.code,
    required this.label,
    required this.active,
    required this.completed,
  });

  final IconData icon;
  final String code;
  final String label;
  final bool active;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final color = completed
        ? AppColors.success
        : active
        ? AppColors.spotlight
        : AppColors.textTertiary;
    return Semantics(
      label: '$label：${active ? '已就绪' : '等待'}',
      child: SizedBox(
        width: 70,
        child: Column(
          children: [
            AnimatedContainer(
              duration: AppMotion.responsive(context, AppMotion.standard),
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: active
                    ? color.withValues(alpha: 0.12)
                    : AppColors.surfaceHigh,
                shape: BoxShape.circle,
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: color.withValues(alpha: 0.2),
                          blurRadius: 20,
                        ),
                      ]
                    : null,
              ),
              child: Icon(icon, color: color, size: 23),
            ),
            const SizedBox(height: 10),
            Text(
              code,
              style: TextStyle(
                color: color,
                fontFamily: 'Cascadia Mono',
                fontSize: 9,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RouteConnector extends StatelessWidget {
  const _RouteConnector({required this.active, required this.duration});

  final bool active;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: AnimatedContainer(
        duration: duration,
        height: 2,
        margin: const EdgeInsets.only(bottom: 38),
        color: active ? AppColors.spotlight : AppColors.outline,
      ),
    );
  }
}

class _StageBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final indigoGlow = Paint()
      ..shader =
          RadialGradient(
            colors: [AppColors.sky.withValues(alpha: 0.17), Colors.transparent],
          ).createShader(
            Rect.fromCircle(
              center: Offset(size.width * 0.86, size.height * 0.18),
              radius: math.max(size.width, size.height) * 0.52,
            ),
          );
    canvas.drawRect(Offset.zero & size, indigoGlow);

    final beam = Path()
      ..moveTo(size.width * 0.7, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width * 0.63, size.height)
      ..lineTo(size.width * 0.38, size.height)
      ..close();
    canvas.drawPath(
      beam,
      Paint()..color = AppColors.spotlight.withValues(alpha: 0.022),
    );

    final linePaint = Paint()
      ..color = AppColors.textPrimary.withValues(alpha: 0.025)
      ..strokeWidth = 1;
    for (var x = 48.0; x < size.width; x += 72) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _StatusGrid extends StatelessWidget {
  const _StatusGrid({required this.server, required this.account});

  final DiscoveredServer? server;
  final AuthenticatedServer? account;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _StatusData(
        number: '01',
        icon: Icons.dns_rounded,
        title: '媒体服务器',
        value: server?.name ?? '等待添加',
        detail: server == null
            ? '自动识别 Jellyfin 与 Emby'
            : '${server!.kind.label} ${server!.version}',
        active: server != null,
      ),
      _StatusData(
        number: '02',
        icon: Icons.shield_rounded,
        title: '安全凭据',
        value: account?.userName ?? '等待登录',
        detail: account == null ? '密码不会保存在本地' : '安全存储 · 自动登录',
        active: account != null,
      ),
      const _StatusData(
        number: '03',
        icon: Icons.movie_filter_rounded,
        title: '播放内核',
        value: 'media_kit / libmpv',
        detail: '硬件解码与多轨字幕已配置',
        active: true,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 820) {
          return Column(
            children: [
              for (var index = 0; index < cards.length; index++) ...[
                _StatusCard(data: cards[index]),
                if (index != cards.length - 1) const SizedBox(height: 12),
              ],
            ],
          );
        }

        return Row(
          children: [
            for (var index = 0; index < cards.length; index++) ...[
              Expanded(child: _StatusCard(data: cards[index])),
              if (index != cards.length - 1) const SizedBox(width: 14),
            ],
          ],
        );
      },
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.data});

  final _StatusData data;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${data.title}：${data.value}，${data.detail}',
      child: Container(
        height: 132,
        padding: const EdgeInsets.all(20),
        decoration: AppGlass.decoration(radius: 16),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: data.active
                    ? AppColors.spotlight.withValues(alpha: 0.1)
                    : AppColors.surfaceHigh,
                borderRadius: AppRadius.borderMenu,
              ),
              child: Icon(
                data.icon,
                color: data.active
                    ? AppColors.spotlight
                    : AppColors.textTertiary,
                size: 22,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Text(
                        data.number,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: data.active
                              ? AppColors.success
                              : AppColors.textTertiary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        data.active ? '就绪' : '等待',
                        style: const TextStyle(
                          color: AppColors.textTertiary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(
                    data.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    data.detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textTertiary,
                      fontSize: 12,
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

class _CapabilityStrip extends StatelessWidget {
  const _CapabilityStrip();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: const [
        _CapabilityChip(icon: Icons.memory_rounded, label: '硬件解码'),
        _CapabilityChip(
          icon: Icons.high_quality_rounded,
          label: '4K / HEVC / AV1',
        ),
        _CapabilityChip(
          icon: Icons.closed_caption_rounded,
          label: 'SRT / ASS / PGS',
        ),
        _CapabilityChip(icon: Icons.security_rounded, label: '本地安全凭据'),
      ],
    );
  }
}

class _CapabilityChip extends StatelessWidget {
  const _CapabilityChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        color: AppColors.surfaceLow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.textTertiary),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(color: AppColors.textTertiary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _StatusData {
  const _StatusData({
    required this.number,
    required this.icon,
    required this.title,
    required this.value,
    required this.detail,
    required this.active,
  });

  final String number;
  final IconData icon;
  final String title;
  final String value;
  final String detail;
  final bool active;
}
