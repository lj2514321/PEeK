import 'package:embyplayer/src/core/domain/local_media_library.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/playback_settings.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/features/home/domain/home_feed.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Ordered startup preloading phases surfaced by [PeekWarmupGate].
enum StartupLoadStage {
  graphicsPipeline(progress: 0.22, label: '正在预热图形渲染管线与界面着色器...', stepIndex: 0),
  sessionAndConfig(progress: 0.48, label: '正在恢复账户会话与本地配置...', stepIndex: 1),
  mediaData(progress: 0.78, label: '正在预加载首页推荐与媒体库目录...', stepIndex: 2),
  artworkCache(progress: 0.94, label: '正在预解码首屏剧照与光影缓存...', stepIndex: 2),
  ready(progress: 1.0, label: '准备就绪，正在进入影院空间...', stepIndex: 3);

  const StartupLoadStage({
    required this.progress,
    required this.label,
    required this.stepIndex,
  });

  final double progress;
  final String label;
  final int stepIndex;
}

/// Snapshot of preloaded session, settings, and initial home media data.
class StartupPreloadBundle {
  const StartupPreloadBundle({
    required this.isReady,
    this.accountState = const ServerAccountState(),
    this.localLibraries = const [],
    this.playbackSettings = const PlaybackSettings(),
    this.playbackSettingsError,
    this.homeFeed,
    this.homeFeedError,
    this.remoteLibraries = const [],
    this.accountKey,
    this.sessionExpired = false,
  });

  final bool isReady;
  final ServerAccountState accountState;
  final List<LocalMediaLibrary> localLibraries;
  final PlaybackSettings playbackSettings;
  final String? playbackSettingsError;
  final HomeFeed? homeFeed;
  final String? homeFeedError;
  final List<MediaItem> remoteLibraries;
  final String? accountKey;
  final bool sessionExpired;

  static String accountKeyFor(AuthenticatedServer account) =>
      '${account.server.serverId}:${account.userId}';
}

/// Holds preloaded startup state so [HomeShell] and [AuthenticatedHomePage]
/// render populated data on their first frame without skeleton flicker.
class StartupBootstrapStore {
  StartupPreloadBundle? _bundle;
  bool _homeFeedConsumed = false;

  StartupPreloadBundle? get bundle => _bundle;

  void commit(StartupPreloadBundle bundle) {
    _bundle = bundle;
    _homeFeedConsumed = false;
  }

  ({HomeFeed? feed, String? error})? consumeHomeFeedFor(
    AuthenticatedServer account,
  ) {
    final current = _bundle;
    if (current == null || _homeFeedConsumed) return null;
    if (current.accountKey != StartupPreloadBundle.accountKeyFor(account)) {
      return null;
    }
    if (current.homeFeed == null && current.homeFeedError == null) {
      return null;
    }
    _homeFeedConsumed = true;
    return (feed: current.homeFeed, error: current.homeFeedError);
  }
}

final startupBootstrapProvider = Provider<StartupBootstrapStore>((ref) {
  return StartupBootstrapStore();
});
