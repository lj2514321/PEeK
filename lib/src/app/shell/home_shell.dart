import 'dart:async';

import 'package:dio/dio.dart';
import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/app/app_routes.dart';
import 'package:embyplayer/src/app/shell/home_shell_overlays.dart';
import 'package:embyplayer/src/app/shell/home_shell_rail.dart';
import 'package:embyplayer/src/app/shell/home_shell_top_bar.dart';
import 'package:embyplayer/src/app/startup_bootstrap.dart';
import 'package:embyplayer/src/core/domain/local_media_library.dart';
import 'package:embyplayer/src/core/domain/playback_settings.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/network/emby_api_helpers.dart';
import 'package:embyplayer/src/core/network/idempotent_retry_interceptor.dart';
import 'package:embyplayer/src/core/network/network_providers.dart';
import 'package:embyplayer/src/core/network/session_expiry_coordinator.dart';
import 'package:embyplayer/src/core/presentation/app_chrome.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/core/presentation/peek_tab_interfaces.dart';
import 'package:embyplayer/src/features/download/data/download_manager_service.dart';
import 'package:embyplayer/src/features/local_library/data/local_media_library_service.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell>
    with SingleTickerProviderStateMixin {
  final _mediaHomePageKey = GlobalKey();
  final _libraryPageKey = GlobalKey();
  final _favoritesPageKey = GlobalKey();
  final _topSearchBarKey = GlobalKey();
  final _actorsPageKey = GlobalKey();
  final _visitedDestinations = <int>{0};
  int _selectedIndex = 0;
  bool _sidebarCollapsed = false;
  late final AnimationController _sidebarController;
  late final Animation<double> _sidebarAnimation;
  DiscoveredServer? _discoveredServer;
  AuthenticatedServer? _authenticatedServer;
  ServerAccountState _accountState = const ServerAccountState();
  List<LocalMediaLibrary> _localLibraries = const [];
  PlaybackSettings _playbackSettings = const PlaybackSettings();
  bool _playbackSettingsLoading = true;
  bool _playbackSettingsSaving = false;
  String? _playbackSettingsError;
  String? _busyProfileId;
  String? _busyLocalLibraryId;
  bool _addingLocalLibrary = false;
  bool _clearingExpiredSession = false;
  late final StreamSubscription<SessionExpiryEvent> _sessionExpirySubscription;
  bool _serverOffline = false;
  bool _isReconnectingServer = false;
  bool _dismissedOfflineBanner = false;
  late final StreamSubscription<bool> _connectivitySubscription;

  static const _destinations = [
    AppShellDestination('首页', Icons.home_rounded, Icons.home_rounded),
    AppShellDestination(
      '媒体库',
      Icons.video_library_rounded,
      Icons.video_library_rounded,
    ),
    AppShellDestination(
      '收藏',
      Icons.favorite_border_rounded,
      Icons.favorite_rounded,
    ),
    AppShellDestination('设置', Icons.tune_rounded, Icons.tune_rounded),
    AppShellDestination(
      '演员',
      Icons.people_outline_rounded,
      Icons.people_rounded,
    ),
    AppShellDestination(
      '仪表盘',
      Icons.analytics_rounded,
      Icons.analytics_rounded,
    ),
    AppShellDestination(
      '下载',
      Icons.downloading_rounded,
      Icons.downloading_rounded,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _sidebarController = AnimationController(
      vsync: this,
      value: _sidebarCollapsed ? 0.0 : 1.0,
      duration: AppMotion.standard,
    );
    _sidebarAnimation = CurvedAnimation(
      parent: _sidebarController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeOutCubic,
    );
    _sessionExpirySubscription = ref
        .read(sessionExpiryProvider)
        .events
        .listen((event) => unawaited(_handleSessionExpired(event)));
    _connectivitySubscription = ref
        .read(serverConnectivityProvider)
        .stream
        .listen((isOffline) {
          if (mounted) {
            setState(() {
              _serverOffline = isOffline;
              if (isOffline) {
                _dismissedOfflineBanner = false;
              }
            });
          }
        });
    _serverOffline = ref.read(serverConnectivityProvider).isOffline;
    final preload = ref.read(startupBootstrapProvider).bundle;
    if (preload != null && preload.isReady) {
      _accountState = preload.accountState;
      _authenticatedServer = preload.accountState.activeSession;
      _discoveredServer =
          preload.accountState.activeSession?.server ??
          (preload.accountState.accounts.isEmpty
              ? null
              : preload.accountState.accounts.first.profile.server);
      _syncTrackedServer(_discoveredServer);
      _localLibraries = preload.localLibraries;
      _playbackSettings = preload.playbackSettings;
      _playbackSettingsLoading = false;
      _playbackSettingsError = preload.playbackSettingsError;
      if (preload.sessionExpired) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_handleSessionExpired());
        });
      }
    } else {
      Future<void>.microtask(_restoreSession);
      Future<void>.microtask(_restoreLocalLibraries);
      Future<void>.microtask(_restorePlaybackSettings);
    }
  }

  @override
  void dispose() {
    _sidebarController.dispose();
    _sessionExpirySubscription.cancel();
    _connectivitySubscription.cancel();
    super.dispose();
  }

  void _syncTrackedServer(
    DiscoveredServer? server, {
    bool resetOffline = false,
  }) {
    ref
        .read(serverConnectivityProvider)
        .setTrackedServer(server?.apiBaseUri, resetOffline: resetOffline);
  }

  Future<void> _restoreSession() async {
    final state = await ref
        .read(serverAuthenticationProvider)
        .restoreSessionState();
    if (!mounted) return;
    final discovered =
        state.activeSession?.server ??
        (state.accounts.isEmpty ? null : state.accounts.first.profile.server);
    _syncTrackedServer(discovered);
    setState(() {
      _accountState = state;
      _authenticatedServer = state.activeSession;
      _discoveredServer = discovered;
    });
  }

  Future<void> _restorePlaybackSettings() async {
    try {
      final settings = await ref.read(playbackSettingsStoreProvider).read();
      if (!mounted) return;
      setState(() {
        _playbackSettings = settings;
        _playbackSettingsLoading = false;
        _playbackSettingsError = null;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _playbackSettingsLoading = false;
        _playbackSettingsError = '无法读取播放设置，已使用原画优先。';
      });
    }
  }

  Future<void> _restoreLocalLibraries() async {
    final libraries = await ref.read(localMediaLibraryProvider).getLibraries();
    if (!mounted) return;
    setState(() => _localLibraries = libraries);
  }

  Future<void> _addLocalLibrary() async {
    if (_addingLocalLibrary) return;
    setState(() => _addingLocalLibrary = true);
    try {
      final path = await getDirectoryPath(
        confirmButtonText: '添加媒体库',
        canCreateDirectories: false,
      );
      if (path == null || !mounted) return;
      final existingPaths = _localLibraries
          .map((library) => library.path.toLowerCase())
          .toSet();
      final library = await ref
          .read(localMediaLibraryProvider)
          .addDirectory(path);
      final libraries = await ref
          .read(localMediaLibraryProvider)
          .getLibraries();
      if (!mounted) return;
      setState(() => _localLibraries = libraries);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            existingPaths.contains(library.path.toLowerCase())
                ? '${library.name} 已经在本地媒体库中'
                : '已添加本地媒体库：${library.name}',
          ),
          action: SnackBarAction(
            label: '打开',
            onPressed: () => _selectDestination(1),
          ),
        ),
      );
    } on LocalMediaLibraryException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _addingLocalLibrary = false);
    }
  }

  Future<void> _removeLocalLibrary(LocalMediaLibrary library) async {
    if (_busyLocalLibraryId != null) return;
    setState(() => _busyLocalLibraryId = library.id);
    try {
      await ref.read(localMediaLibraryProvider).removeLibrary(library.id);
      final libraries = await ref
          .read(localMediaLibraryProvider)
          .getLibraries();
      if (!mounted) return;
      setState(() => _localLibraries = libraries);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已移除本地媒体库：${library.name}（文件未被删除）')),
      );
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('无法移除本地媒体库，请稍后重试。')));
    } finally {
      if (mounted) setState(() => _busyLocalLibraryId = null);
    }
  }

  int _activeDownloadCount() =>
      DownloadManagerService.instance.activeDownloadingCount;

  Future<void> _changePlaybackBitrate(PlaybackBitrate bitrate) async {
    await _savePlaybackSettings(
      _playbackSettings.copyWith(maxStreamingBitrate: bitrate),
    );
  }

  Future<void> _changeHardwareDecodingMode(HardwareDecodingMode mode) async {
    await _savePlaybackSettings(
      _playbackSettings.copyWith(hardwareDecodingMode: mode),
    );
  }

  Future<void> _changeEnableMiniPlayer(bool enabled) async {
    await _savePlaybackSettings(
      _playbackSettings.copyWith(enableMiniPlayer: enabled),
    );
  }

  Future<void> _changeUseExternalPlayer(bool enabled) async {
    await _savePlaybackSettings(
      _playbackSettings.copyWith(useExternalPlayer: enabled),
    );
  }

  Future<void> _changeExternalPlayerPath(String? path) async {
    await _savePlaybackSettings(
      _playbackSettings.copyWith(
        externalPlayerPath: path,
        clearExternalPlayerPath: path == null,
      ),
    );
  }

  Future<void> _changeLongPressSpeed(double speed) async {
    await _savePlaybackSettings(
      _playbackSettings.copyWith(longPressSpeed: speed),
    );
  }

  Future<void> _savePlaybackSettings(PlaybackSettings updated) async {
    if (_playbackSettingsLoading ||
        _playbackSettingsSaving ||
        updated == _playbackSettings) {
      return;
    }
    final previous = _playbackSettings;
    setState(() {
      _playbackSettings = updated;
      _playbackSettingsSaving = true;
      _playbackSettingsError = null;
    });
    try {
      await ref.read(playbackSettingsStoreProvider).write(updated);
    } on Object {
      if (!mounted) return;
      setState(() {
        _playbackSettings = previous;
        _playbackSettingsError = '无法保存播放设置，已恢复之前的选择。';
      });
    } finally {
      if (mounted) setState(() => _playbackSettingsSaving = false);
    }
  }

  Future<void> _showAddServerDialog() async {
    final result = await AppRoutes.showAddServerDialog(context);
    if (result == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已找到 ${result.kind.label} 服务器：${result.name}')),
    );
    await _showLoginDialog(result);
  }

  Future<AuthenticatedServer?> _showLoginDialog([
    DiscoveredServer? discovered,
    String? initialUsername,
  ]) async {
    final server = discovered ?? _discoveredServer;
    if (server == null) return null;

    final result = await AppRoutes.showLoginDialog(
      context,
      server: server,
      initialUsername: initialUsername,
    );
    if (result == null || !mounted) return null;

    final state = await ref
        .read(serverAuthenticationProvider)
        .restoreSessionState();
    if (!mounted) return result;

    _syncTrackedServer(result.server, resetOffline: true);
    setState(() {
      _accountState = state;
      _discoveredServer = result.server;
      _authenticatedServer = result;
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('已安全登录：${result.userName}')));
    return result;
  }

  Future<void> _switchAccount(ServerAccountEntry entry) async {
    final session = entry.session;
    if (session == null ||
        session.profileId == _authenticatedServer?.profileId) {
      return;
    }
    await _runAccountAction(entry.profile.id, () async {
      await ref.read(serverAuthenticationProvider).activate(session);
      final state = await ref
          .read(serverAuthenticationProvider)
          .restoreSessionState();
      if (!mounted) return;
      _syncTrackedServer(session.server, resetOffline: true);
      setState(() {
        _accountState = state;
        _authenticatedServer = session;
        _discoveredServer = session.server;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已切换到 ${session.server.name} · ${session.userName}'),
        ),
      );
    });
  }

  Future<void> _loginAccount(ServerAccountEntry entry) async {
    await _runAccountAction(entry.profile.id, () async {
      await _showLoginDialog(entry.profile.server, entry.profile.userName);
    });
  }

  Future<void> _logoutAccount(ServerAccountEntry entry) async {
    final session = entry.session;
    if (session == null) return;
    await _runAccountAction(entry.profile.id, () async {
      final wasActive = session.profileId == _authenticatedServer?.profileId;
      await ref.read(serverAuthenticationProvider).logout(session);
      final state = await ref
          .read(serverAuthenticationProvider)
          .restoreSessionState();
      if (!mounted) return;
      if (wasActive) {
        _syncTrackedServer(session.server, resetOffline: true);
      }
      setState(() {
        _accountState = state;
        if (wasActive) {
          _authenticatedServer = null;
          _discoveredServer = session.server;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已退出 ${entry.profile.userName}，服务器资料仍然保留。')),
      );
    });
  }

  Future<void> _removeAccount(ServerAccountEntry entry) async {
    await _runAccountAction(entry.profile.id, () async {
      final wasActive = entry.profile.id == _authenticatedServer?.profileId;
      await ref.read(serverAuthenticationProvider).remove(entry.profile);
      final state = await ref
          .read(serverAuthenticationProvider)
          .restoreSessionState();
      if (!mounted) return;
      final nextServer = state.accounts.isEmpty
          ? null
          : state.accounts.first.profile.server;
      if (wasActive) {
        _syncTrackedServer(nextServer, resetOffline: true);
      }
      setState(() {
        _accountState = state;
        if (wasActive) {
          _authenticatedServer = null;
          _discoveredServer = nextServer;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已移除 ${entry.profile.name} 的本地资料。')),
      );
    });
  }

  Future<void> _runAccountAction(
    String profileId,
    Future<void> Function() action,
  ) async {
    if (_busyProfileId != null) return;
    setState(() => _busyProfileId = profileId);
    try {
      await action();
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('无法完成服务器账户操作，请稍后重试。')));
      }
    } finally {
      if (mounted) setState(() => _busyProfileId = null);
    }
  }

  void _selectDestination(int index) {
    if (_topSearchBarKey.currentState case final PeekSearchBarHost host) {
      host.unfocus();
    }
    if (_selectedIndex == index) {
      switch (index) {
        case 0:
          if (_mediaHomePageKey.currentState case final PeekScrollableTab tab) {
            tab.scrollToTop();
          }
          return;
        case 1:
          if (_libraryPageKey.currentState case final PeekScrollableTab tab) {
            tab.scrollToTop();
          }
          return;
        case 2:
          if (_favoritesPageKey.currentState case final PeekScrollableTab tab) {
            tab.scrollToTop();
          }
          return;
        case 4:
          if (_actorsPageKey.currentState case final PeekScrollableTab tab) {
            tab.scrollToTop();
          }
          return;
        default:
          return;
      }
    }
    final isUnvisited =
        !_visitedDestinations.contains(index) && !AppMotion.isTest;

    // Frame 0: Immediately update selectedIndex so the sidebar liquid rail,
    // top command bar, and page transition initiate instantly without jank.
    setState(() {
      _selectedIndex = index;
      if (!isUnvisited) {
        _visitedDestinations.add(index);
      }
    });

    // Frame 1: For unvisited heavy destinations, defer their full widget tree instantiation
    // by one frame so the sidebar's liquid rail spring is completely airborne and unblocked!
    if (isUnvisited) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_visitedDestinations.contains(index)) {
          setState(() {
            _visitedDestinations.add(index);
          });
        }
      });
    }
  }

  void _openSearch() {
    if (_topSearchBarKey.currentState case final PeekSearchBarHost host) {
      host.focus();
    }
  }

  void _toggleSidebar() {
    final nextCollapsed = !_sidebarCollapsed;
    _sidebarCollapsed = nextCollapsed;
    final target = nextCollapsed ? 0.0 : 1.0;
    final duration = AppMotion.responsive(context, AppMotion.standard);
    if (MediaQuery.disableAnimationsOf(context)) {
      _sidebarController.value = target;
      setState(() {});
    } else {
      setState(() {});
      _sidebarController.animateTo(target, duration: duration).then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _handleSessionExpired([SessionExpiryEvent? event]) async {
    final coordinator = ref.read(sessionExpiryProvider);
    final account = _authenticatedServer;
    if (account == null) {
      if (event != null) coordinator.acknowledge(event);
      return;
    }
    if (event != null && !event.matches(account.accessToken)) {
      coordinator.acknowledge(event);
      return;
    }
    if (_clearingExpiredSession) return;
    _clearingExpiredSession = true;
    try {
      await ref.read(serverAuthenticationProvider).logout(account);
    } on Object {
      // The in-memory session still needs to be cleared if secure storage fails.
    }
    final state = await ref
        .read(serverAuthenticationProvider)
        .restoreSessionState();
    if (!mounted) {
      if (event != null) coordinator.acknowledge(event);
      return;
    }
    setState(() {
      _accountState = state;
      _authenticatedServer = null;
      _discoveredServer = account.server;
      _selectedIndex = 0;
      _clearingExpiredSession = false;
    });
    if (event != null) coordinator.acknowledge(event);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('登录已失效，请重新登录服务器。')));
  }

  void _refreshActiveTabOnReconnect() {
    final activeState = switch (_selectedIndex) {
      0 => _mediaHomePageKey.currentState,
      1 => _libraryPageKey.currentState,
      2 => _favoritesPageKey.currentState,
      4 => _actorsPageKey.currentState,
      _ => null,
    };
    if (activeState case final PeekRefreshableTab tab) {
      tab.refreshOnReconnect();
    }
  }

  Future<void> _retryServerConnection() async {
    if (_isReconnectingServer) return;
    setState(() => _isReconnectingServer = true);
    final account = _authenticatedServer;
    final server = account?.server ?? _discoveredServer;
    if (server != null) {
      try {
        final apiUri = EmbyApiHelpers.appendPath(
          server.apiBaseUri,
          'System/Info/Public',
        );
        final dio = ref.read(dioProvider);
        await dio.getUri<Object?>(
          apiUri,
          options: Options(
            sendTimeout: const Duration(seconds: 8),
            receiveTimeout: const Duration(seconds: 8),
            extra: const {
              ServerConnectivityInterceptor.ignoreConnectivityKey: true,
              IdempotentRetryInterceptor.noRetryKey: true,
            },
          ),
        );
        if (mounted) {
          ref.read(serverConnectivityProvider).reportOnline();
          setState(() {
            _serverOffline = false;
            _isReconnectingServer = false;
          });
          _refreshActiveTabOnReconnect();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              duration: Duration(seconds: 2),
              content: Text('已成功恢复与服务器的连接。'),
            ),
          );
        }
        return;
      } catch (error) {
        debugPrint('Server reconnect check failed: $error');
      }
    }
    if (mounted) {
      setState(() => _isReconnectingServer = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 2),
          content: Text('连接失败，服务器暂不可达，请检查网络或稍后重试。'),
        ),
      );
    }
  }

  Future<void> _showKeyboardShortcutsDialog() async {
    await peekShow3DDialog<void>(
      context: context,
      builder: (context) => const KeyboardShortcutsDialog(),
    );
  }

  void _showMoreDestinationsSheet() {
    peekShowSheet<void>(
      context: context,
      builder: (sheetContext) {
        return MoreDestinationsSheet(
          selectedIndex: _selectedIndex,
          onSelect: (index) {
            Navigator.pop(sheetContext);
            _selectDestination(index);
          },
          onShortcuts: () {
            Navigator.pop(sheetContext);
            _showKeyboardShortcutsDialog();
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          final nav = Navigator.maybeOf(context);
          if (nav != null && nav.canPop()) {
            nav.maybePop();
          }
        },
        const SingleActivator(LogicalKeyboardKey.slash, shift: true): () {
          _showKeyboardShortcutsDialog();
        },
        const SingleActivator(LogicalKeyboardKey.f1): () {
          _showKeyboardShortcutsDialog();
        },
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
          _openSearch();
        },
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () {
          _toggleSidebar();
        },
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): () {
          _selectDestination(0);
        },
        const SingleActivator(LogicalKeyboardKey.digit2, control: true): () {
          _selectDestination(1);
        },
        const SingleActivator(LogicalKeyboardKey.digit3, control: true): () {
          _selectDestination(2);
        },
        const SingleActivator(LogicalKeyboardKey.digit4, control: true): () {
          _selectDestination(3);
        },
        const SingleActivator(LogicalKeyboardKey.digit5, control: true): () {
          _selectDestination(4);
        },
        const SingleActivator(LogicalKeyboardKey.digit6, control: true): () {
          _selectDestination(5);
        },
        const SingleActivator(LogicalKeyboardKey.digit7, control: true): () {
          _selectDestination(6);
        },
      },
      child: Listener(
        onPointerDown: (event) {
          PeekMotionOrigin.recordTapAlignment(
            context,
            event.position,
            pointer: event.pointer,
          );
          if (event.buttons == kBackMouseButton) {
            final nav = Navigator.maybeOf(context);
            if (nav != null && nav.canPop()) {
              nav.maybePop();
            }
          }
        },
        child: Focus(
          autofocus: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showRail = constraints.maxWidth >= 720;
              final canExtendRail = constraints.maxWidth >= 1040;
              final extendedRail = canExtendRail && !_sidebarCollapsed;
              final compactContent = constraints.maxWidth < 900;
              final disableAnimations = MediaQuery.disableAnimationsOf(context);
              if (disableAnimations) {
                _sidebarController.value = extendedRail ? 1.0 : 0.0;
              } else if (!canExtendRail &&
                  _sidebarController.value > 0.0 &&
                  !_sidebarController.isAnimating) {
                _sidebarController.value = 0.0;
              } else if (canExtendRail &&
                  !_sidebarCollapsed &&
                  _sidebarController.value < 1.0 &&
                  !_sidebarController.isAnimating) {
                _sidebarController.value = 1.0;
              }

              final mainContent = Stack(
                fit: StackFit.expand,
                children: [
                  ShellChromeInsets(
                    top: AppChrome.shellTopBarInset,
                    child: PeekIndexedTransitionStack(
                      key: const ValueKey('main-page-view'),
                      index: _selectedIndex,
                      children: [
                        _KeepAliveDestination(
                          active: _selectedIndex == 0,
                          child: _authenticatedServer == null
                              ? AppRoutes.buildConnectionHome(
                                  key: const ValueKey('connection-home'),
                                  server: _discoveredServer,
                                  account: null,
                                  onAddServer: _showAddServerDialog,
                                  onLogin: _showLoginDialog,
                                  onOpenLibrary: () {
                                    _selectDestination(1);
                                  },
                                )
                              : AppRoutes.buildAuthenticatedHome(
                                  key: _mediaHomePageKey,
                                  account: _authenticatedServer!,
                                  active: _selectedIndex == 0,
                                  onOpenLibrary: () {
                                    _selectDestination(1);
                                  },
                                  onSessionExpired: _handleSessionExpired,
                                ),
                        ),
                        _KeepAliveDestination(
                          active: _selectedIndex == 1,
                          child: _visitedDestinations.contains(1)
                              ? AppRoutes.buildMediaLibraryTab(
                                  key: _libraryPageKey,
                                  account: _authenticatedServer,
                                  localLibraries: _localLibraries,
                                  onAddLocalLibrary: _addLocalLibrary,
                                  onGoHome: () => _selectDestination(0),
                                  onSessionExpired: _handleSessionExpired,
                                )
                              : const SizedBox.shrink(),
                        ),
                        _KeepAliveDestination(
                          active: _selectedIndex == 2,
                          child: _visitedDestinations.contains(2)
                              ? AppRoutes.buildFavoritesTab(
                                  key: _favoritesPageKey,
                                  account: _authenticatedServer,
                                  onGoHome: () => _selectDestination(0),
                                  onOpenLibrary: () => _selectDestination(1),
                                  onSessionExpired: _handleSessionExpired,
                                )
                              : const SizedBox.shrink(),
                        ),
                        _KeepAliveDestination(
                          active: _selectedIndex == 3,
                          child: _visitedDestinations.contains(3)
                              ? AppRoutes.buildServerAccountsTab(
                                  key: const ValueKey('server-accounts'),
                                  state: _accountState,
                                  busyProfileId: _busyProfileId,
                                  onAddServer: _showAddServerDialog,
                                  localLibraries: _localLibraries,
                                  addingLocalLibrary: _addingLocalLibrary,
                                  busyLocalLibraryId: _busyLocalLibraryId,
                                  onAddLocalLibrary: _addLocalLibrary,
                                  onRemoveLocalLibrary: _removeLocalLibrary,
                                  activeDownloadCount: _activeDownloadCount,
                                  onSwitch: _switchAccount,
                                  onLogin: _loginAccount,
                                  onLogout: _logoutAccount,
                                  onRemove: _removeAccount,
                                  onGoHome: () => _selectDestination(0),
                                  playbackSettings: _playbackSettings,
                                  playbackSettingsLoading:
                                      _playbackSettingsLoading,
                                  playbackSettingsSaving:
                                      _playbackSettingsSaving,
                                  playbackSettingsError: _playbackSettingsError,
                                  onPlaybackBitrateChanged: (bitrate) =>
                                      unawaited(
                                        _changePlaybackBitrate(bitrate),
                                      ),
                                  onEnableMiniPlayerChanged: (enabled) =>
                                      unawaited(
                                        _changeEnableMiniPlayer(enabled),
                                      ),
                                  onUseExternalPlayerChanged: (enabled) =>
                                      unawaited(
                                        _changeUseExternalPlayer(enabled),
                                      ),
                                  onExternalPlayerPathChanged: (path) =>
                                      unawaited(
                                        _changeExternalPlayerPath(path),
                                      ),
                                  onHardwareDecodingModeChanged: (mode) =>
                                      unawaited(
                                        _changeHardwareDecodingMode(mode),
                                      ),
                                  onLongPressSpeedChanged: (speed) =>
                                      unawaited(_changeLongPressSpeed(speed)),
                                )
                              : const SizedBox.shrink(),
                        ),
                        _KeepAliveDestination(
                          active: _selectedIndex == 4,
                          child: _visitedDestinations.contains(4)
                              ? AppRoutes.buildActorsTab(
                                  key: _actorsPageKey,
                                  account: _authenticatedServer,
                                  onOpenLibrary: () => _selectDestination(1),
                                  onSessionExpired: _handleSessionExpired,
                                )
                              : const SizedBox.shrink(),
                        ),
                        _KeepAliveDestination(
                          active: _selectedIndex == 5,
                          child: _visitedDestinations.contains(5)
                              ? AppRoutes.buildAnalyticsTab()
                              : const SizedBox.shrink(),
                        ),
                        _KeepAliveDestination(
                          active: _selectedIndex == 6,
                          child: _visitedDestinations.contains(6)
                              ? AppRoutes.buildDownloadsTab()
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        HomeShellTopCommandBar(
                          compact: compactContent,
                          screenWidth: constraints.maxWidth,
                          extendedRail: extendedRail,
                          destination: _destinations[_selectedIndex],
                          server: _discoveredServer,
                          account: _authenticatedServer,
                          searchBarKey: _topSearchBarKey,
                          onAccount: () => _selectDestination(3),
                          onShortcuts: _showKeyboardShortcutsDialog,
                          isRouteTransitioning: _sidebarController.isAnimating,
                        ),
                        AnimatedSize(
                          duration: AppMotion.responsive(
                            context,
                            AppMotion.standard,
                          ),
                          curve: AppMotion.enterCurve,
                          child: (_serverOffline && !_dismissedOfflineBanner)
                              ? OfflineStatusBanner(
                                  serverName:
                                      _authenticatedServer?.server.name ??
                                      _discoveredServer?.name ??
                                      '媒体服务器',
                                  isReconnecting: _isReconnectingServer,
                                  onRetry: _retryServerConnection,
                                  onDismiss: () => setState(
                                    () => _dismissedOfflineBanner = true,
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              return Scaffold(
                backgroundColor: Colors.transparent,
                body: AmbientBackdrop(
                  child: SafeArea(
                    child: AnimatedBuilder(
                      animation: _sidebarAnimation,
                      builder: (context, child) {
                        final progress = _sidebarAnimation.value;
                        final currentRailWidth = showRail
                            ? (80.0 + (144.0 * progress))
                            : 0.0;
                        final isAnimating = _sidebarController.isAnimating;
                        final fixedAnimatingWidth =
                            (constraints.maxWidth - 80.0).clamp(
                              0.0,
                              constraints.maxWidth,
                            );
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            Positioned(
                              left: currentRailWidth,
                              top: 0,
                              right: (showRail && isAnimating) ? null : 0,
                              width: (showRail && isAnimating)
                                  ? fixedAnimatingWidth
                                  : null,
                              bottom: 0,
                              child: KeyedSubtree(
                                key: const ValueKey('main-content-pane'),
                                child: child!,
                              ),
                            ),
                            if (showRail)
                              Positioned(
                                left: 0,
                                top: 0,
                                bottom: 0,
                                child: KeyedSubtree(
                                  key: const ValueKey(
                                    'app-rail-isolated-boundary',
                                  ),
                                  child: HomeShellRail(
                                    extended:
                                        canExtendRail && !_sidebarCollapsed,
                                    progress: progress,
                                    isAnimating: isAnimating,
                                    destinations: _destinations,
                                    selectedIndex: _selectedIndex,
                                    onSelected: _selectDestination,
                                    canToggle: canExtendRail,
                                    onToggle: _toggleSidebar,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                      child: mainContent,
                    ),
                  ),
                ),
                bottomNavigationBar: showRail
                    ? null
                    : HomeShellCompactBottomNav(
                        selectedIndex: _selectedIndex,
                        onDestinationSelected: _selectDestination,
                        onOpenMore: _showMoreDestinationsSheet,
                      ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _KeepAliveDestination extends StatefulWidget {
  const _KeepAliveDestination({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_KeepAliveDestination> createState() => _KeepAliveDestinationState();
}

class _KeepAliveDestinationState extends State<_KeepAliveDestination>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
