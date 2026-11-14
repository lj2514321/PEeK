import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:embyplayer/src/app/app_chrome.dart';
import 'package:embyplayer/src/app/glass.dart';
import 'package:embyplayer/src/app/theme.dart';
import 'package:embyplayer/src/core/network/network_providers.dart';
import 'package:embyplayer/src/core/network/session_expiry_coordinator.dart';
import 'package:embyplayer/src/core/presentation/peek_keycap_badge.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:embyplayer/src/features/analytics/presentation/analytics_dashboard_page.dart';
import 'package:embyplayer/src/features/download/presentation/downloads_page.dart';
import 'package:embyplayer/src/features/favorites/presentation/favorites_page.dart';
import 'package:embyplayer/src/features/home/presentation/connection_dialogs.dart';
import 'package:embyplayer/src/features/home/presentation/authenticated_home_page.dart';
import 'package:embyplayer/src/features/library/presentation/media_library_page.dart';
import 'package:embyplayer/src/features/local_library/data/local_media_library_service.dart';
import 'package:embyplayer/src/features/local_library/domain/local_media_library.dart';
import 'package:embyplayer/src/features/people/presentation/actors_page.dart';
import 'package:embyplayer/src/features/player/domain/playback_settings.dart';
import 'package:embyplayer/src/features/search/presentation/top_search_bar.dart';
import 'package:embyplayer/src/features/servers/domain/server.dart';
import 'package:embyplayer/src/features/servers/presentation/server_accounts_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_selector/file_selector.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell>
    with SingleTickerProviderStateMixin {
  final _mediaHomePageKey = GlobalKey<AuthenticatedHomePageState>();
  final _libraryPageKey = GlobalKey<MediaLibraryPageState>();
  final _favoritesPageKey = GlobalKey<FavoritesPageState>();
  final _topSearchBarKey = GlobalKey<TopSearchBarState>();
  final _actorsPageKey = GlobalKey<ActorsPageState>();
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
  bool _routeTransitioning = false;
  Animation<double>? _routeSecondaryAnimation;
  late final StreamSubscription<SessionExpiryEvent> _sessionExpirySubscription;
  bool _serverOffline = false;
  bool _isReconnectingServer = false;
  bool _dismissedOfflineBanner = false;
  late final StreamSubscription<bool> _connectivitySubscription;

  static const _destinations = [
    _AppDestination('首页', Icons.home_rounded, Icons.home_rounded),
    _AppDestination(
      '媒体库',
      Icons.video_library_rounded,
      Icons.video_library_rounded,
    ),
    _AppDestination(
      '收藏',
      Icons.favorite_border_rounded,
      Icons.favorite_rounded,
    ),
    _AppDestination('设置', Icons.tune_rounded, Icons.tune_rounded),
    _AppDestination('演员', Icons.people_outline_rounded, Icons.people_rounded),
    _AppDestination('仪表盘', Icons.analytics_rounded, Icons.analytics_rounded),
    _AppDestination(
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
    Future<void>.microtask(_restoreSession);
    Future<void>.microtask(_restoreLocalLibraries);
    Future<void>.microtask(_restorePlaybackSettings);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final secAnim = ModalRoute.of(context)?.secondaryAnimation;
    if (_routeSecondaryAnimation != secAnim) {
      _routeSecondaryAnimation?.removeStatusListener(_onRouteSecondaryStatus);
      _routeSecondaryAnimation = secAnim;
      _routeSecondaryAnimation?.addStatusListener(_onRouteSecondaryStatus);
      if (secAnim != null) {
        _routeTransitioning =
            secAnim.status == AnimationStatus.forward ||
            secAnim.status == AnimationStatus.reverse;
      } else {
        _routeTransitioning = false;
      }
    }
  }

  void _onRouteSecondaryStatus(AnimationStatus status) {
    if (!mounted) return;
    final transitioning =
        status == AnimationStatus.forward || status == AnimationStatus.reverse;
    if (_routeTransitioning != transitioning) {
      setState(() => _routeTransitioning = transitioning);
    }
  }

  @override
  void dispose() {
    _routeSecondaryAnimation?.removeStatusListener(_onRouteSecondaryStatus);
    _sidebarController.dispose();
    _sessionExpirySubscription.cancel();
    _connectivitySubscription.cancel();
    super.dispose();
  }

  Future<void> _restoreSession() async {
    final state = await ref
        .read(serverAuthenticationProvider)
        .restoreSessionState();
    if (!mounted) return;
    setState(() {
      _accountState = state;
      _authenticatedServer = state.activeSession;
      _discoveredServer =
          state.activeSession?.server ??
          (state.accounts.isEmpty ? null : state.accounts.first.profile.server);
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
    final result = await peekShow3DDialog<DiscoveredServer>(
      context: context,
      builder: (context) => const AddServerDialog(),
    );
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

    final result = await peekShow3DDialog<AuthenticatedServer>(
      context: context,
      builder: (context) =>
          LoginDialog(server: server, initialUsername: initialUsername),
    );
    if (result == null || !mounted) return null;

    final state = await ref
        .read(serverAuthenticationProvider)
        .restoreSessionState();
    if (!mounted) return result;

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
      setState(() {
        _accountState = state;
        if (wasActive) {
          _authenticatedServer = null;
          _discoveredServer = state.accounts.isEmpty
              ? null
              : state.accounts.first.profile.server;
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
    _topSearchBarKey.currentState?.unfocus();
    if (_selectedIndex == index) {
      switch (index) {
        case 0:
          _mediaHomePageKey.currentState?.scrollToTop();
          return;
        case 1:
          _libraryPageKey.currentState?.scrollToTop();
          return;
        case 2:
          _favoritesPageKey.currentState?.scrollToTop();
          return;
        case 4:
          _actorsPageKey.currentState?.scrollToTop();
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
    _topSearchBarKey.currentState?.focus();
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

  Future<void> _retryServerConnection() async {
    if (_isReconnectingServer) return;
    setState(() => _isReconnectingServer = true);
    final account = _authenticatedServer;
    final server = account?.server ?? _discoveredServer;
    if (server != null) {
      try {
        final apiUri = server.apiBaseUri.resolve('System/Info/Public');
        final dio = ref.read(dioProvider);
        await dio.getUri(
          apiUri,
          options: Options(
            sendTimeout: const Duration(seconds: 4),
            receiveTimeout: const Duration(seconds: 4),
          ),
        );
        if (mounted) {
          ref.read(serverConnectivityProvider).reportOnline();
          setState(() {
            _serverOffline = false;
            _isReconnectingServer = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              duration: Duration(seconds: 2),
              content: Text('已成功恢复与服务器的连接。'),
            ),
          );
        }
        return;
      } catch (_) {
        // Server still unreachable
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
      builder: (context) => const _KeyboardShortcutsDialog(),
    );
  }

  void _showMoreDestinationsSheet() {
    peekShowSheet<void>(
      context: context,
      builder: (sheetContext) {
        return _MoreDestinationsSheet(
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

              final mainContent = Column(
                children: [
                  _TopCommandBar(
                    compact: compactContent,
                    screenWidth: constraints.maxWidth,
                    extendedRail: extendedRail,
                    destination: _destinations[_selectedIndex],
                    server: _discoveredServer,
                    account: _authenticatedServer,
                    searchBarKey: _topSearchBarKey,
                    onAccount: () => _selectDestination(3),
                    onShortcuts: _showKeyboardShortcutsDialog,
                    isRouteTransitioning: _routeTransitioning,
                  ),
                  AnimatedSize(
                    duration: AppMotion.responsive(context, AppMotion.standard),
                    curve: AppMotion.enterCurve,
                    child: (_serverOffline && !_dismissedOfflineBanner)
                        ? _OfflineStatusBanner(
                            serverName: _authenticatedServer?.server.name ??
                                _discoveredServer?.name ??
                                '媒体服务器',
                            isReconnecting: _isReconnectingServer,
                            onRetry: _retryServerConnection,
                            onDismiss: () =>
                                setState(() => _dismissedOfflineBanner = true),
                          )
                        : const SizedBox.shrink(),
                  ),
                  Expanded(
                    child: PeekIndexedTransitionStack(
                      key: const ValueKey('main-page-view'),
                      index: _selectedIndex,
                      children: [
                        _KeepAliveDestination(
                          active: _selectedIndex == 0,
                          child: _authenticatedServer == null
                              ? _HomePage(
                                  key: const ValueKey('connection-home'),
                                  server: _discoveredServer,
                                  account: null,
                                  onAddServer: _showAddServerDialog,
                                  onLogin: _showLoginDialog,
                                  onOpenLibrary: () {
                                    _selectDestination(1);
                                  },
                                )
                              : AuthenticatedHomePage(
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
                              ? MediaLibraryPage(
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
                              ? FavoritesPage(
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
                              ? ServerAccountsPage(
                                  key: const ValueKey('server-accounts'),
                                  state: _accountState,
                                  busyProfileId: _busyProfileId,
                                  onAddServer: _showAddServerDialog,
                                  localLibraries: _localLibraries,
                                  addingLocalLibrary: _addingLocalLibrary,
                                  busyLocalLibraryId: _busyLocalLibraryId,
                                  onAddLocalLibrary: _addLocalLibrary,
                                  onRemoveLocalLibrary: _removeLocalLibrary,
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
                              ? ActorsPage(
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
                              ? const AnalyticsDashboardPage()
                              : const SizedBox.shrink(),
                        ),
                        _KeepAliveDestination(
                          active: _selectedIndex == 6,
                          child: _visitedDestinations.contains(6)
                              ? const DownloadsPage()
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
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            Positioned(
                              left: currentRailWidth,
                              top: 0,
                              right: 0,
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
                                  child: _AppRail(
                                    extended:
                                        canExtendRail && !_sidebarCollapsed,
                                    progress: progress,
                                    isAnimating:
                                        isAnimating || _routeTransitioning,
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
                    : _CompactBottomNav(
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

class _AppRail extends StatelessWidget {
  const _AppRail({
    required this.extended,
    required this.progress,
    required this.isAnimating,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.canToggle,
    required this.onToggle,
  });

  final bool extended;
  final double progress;
  final bool isAnimating;
  final List<_AppDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool canToggle;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final width = 80.0 + (144.0 * progress);
    return SizedBox(
      key: const ValueKey('app-sidebar'),
      width: width,
      child: Container(
        margin: EdgeInsets.zero,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.18),
              Colors.white.withValues(alpha: 0.06),
            ],
          ),
          borderRadius: AppRadius.borderRadius,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.34),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.38),
              blurRadius: 38,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: AppRadius.borderRadius,
          child: Stack(
            children: [
              if (!isAnimating)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 224,
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 38, sigmaY: 38),
                    child: const SizedBox.expand(),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: 208,
                  maxWidth: 208,
                  child: _AppRailContents(
                    extended: extended,
                    progress: progress,
                    destinations: destinations,
                    selectedIndex: selectedIndex,
                    onSelected: onSelected,
                    canToggle: canToggle,
                    onToggle: onToggle,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppRailContents extends StatelessWidget {
  const _AppRailContents({
    required this.extended,
    required this.progress,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.canToggle,
    required this.onToggle,
  });

  final bool extended;
  final double progress;
  final List<_AppDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool canToggle;
  final VoidCallback onToggle;

  static const List<int> _mediaGroup = [0, 1, 2, 4];
  static const List<int> _utilityGroup = [5, 6, 3];

  static double destinationYOffset(int index) {
    switch (index) {
      case 0:
        return 0.0;
      case 1:
        return 52.0;
      case 2:
        return 104.0;
      case 4:
        return 156.0;
      case 5:
        return 224.0;
      case 6:
        return 276.0;
      case 3:
        return 328.0;
      default:
        return index * 52.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pillWidth = 44.0 + (148.0 * progress);
    final listHorizontalPadding = 10.0 - (2.0 * progress);
    return Column(
      children: [
        _RailBrand(progress: _motionInterval(progress, 0.1, 0.55)),
        _RailToggle(
          extended: extended,
          revealProgress: _motionInterval(progress, 0.16, 0.62),
          enabled: canToggle,
          onPressed: onToggle,
        ),
        const SizedBox(height: 18),
        Expanded(
          child: PeekSmoothScroll(
            child: ListView(
              padding: EdgeInsets.symmetric(horizontal: listHorizontalPadding),
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _LiquidRailIndicator(
                      key: const ValueKey('liquid-rail-indicator'),
                      selectedIndex: selectedIndex,
                      pillWidth: pillWidth,
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Media exploration group
                        for (var i = 0; i < _mediaGroup.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _RailDestination(
                              destination: destinations[_mediaGroup[i]],
                              extended: extended,
                              pillWidth: pillWidth,
                              revealProgress: _motionInterval(
                                progress,
                                0.22 + (i * 0.055),
                                0.68 + (i * 0.055),
                              ),
                              selected: _mediaGroup[i] == selectedIndex,
                              onTap: () => onSelected(_mediaGroup[i]),
                            ),
                          ),
                        // Frosted architectural micro-divider
                        _RailSectionDivider(
                          extended: extended,
                          progress: progress,
                          label: '系统管理',
                        ),
                        // System utilities group
                        for (var i = 0; i < _utilityGroup.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _RailDestination(
                              destination: destinations[_utilityGroup[i]],
                              extended: extended,
                              pillWidth: pillWidth,
                              revealProgress: _motionInterval(
                                progress,
                                0.44 + (i * 0.055),
                                0.88 + (i * 0.055),
                              ),
                              selected: _utilityGroup[i] == selectedIndex,
                              onTap: () => onSelected(_utilityGroup[i]),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Apple Dynamic Island-inspired Asymmetric Liquid Stretch Indicator.
///
/// When moving between rail items, the leading edge shoots ahead while the
/// trailing edge follows with elastic tension, causing the glass capsule to
/// stretch like a liquid droplet across the gap before snapping into place.
class _LiquidRailIndicator extends StatefulWidget {
  const _LiquidRailIndicator({
    super.key,
    required this.selectedIndex,
    required this.pillWidth,
  });

  final int selectedIndex;
  final double pillWidth;

  @override
  State<_LiquidRailIndicator> createState() => _LiquidRailIndicatorState();
}

class _LiquidRailIndicatorState extends State<_LiquidRailIndicator>
    with SingleTickerProviderStateMixin {
  static const double _pillHeight = 44.0;

  late final AnimationController _controller;
  late double _fromTop;
  late double _toTop;

  @override
  void initState() {
    super.initState();
    _fromTop = _AppRailContents.destinationYOffset(widget.selectedIndex);
    _toTop = _fromTop;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(_LiquidRailIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex == oldWidget.selectedIndex) return;

    final targetTop = _AppRailContents.destinationYOffset(widget.selectedIndex);
    if (AppMotion.isTest || MediaQuery.disableAnimationsOf(context)) {
      _fromTop = targetTop;
      _toTop = targetTop;
      _controller.value = 1.0;
      return;
    }

    _fromTop = _currentTopEdge;
    _toTop = targetTop;
    _controller.forward(from: 0.0);
  }

  double get _currentTopEdge {
    final raw = _controller.value;
    final movingDown = _toTop >= _fromTop;
    final curve = movingDown
        ? const Interval(0.14, 1.0, curve: Cubic(0.28, 1.32, 0.52, 1.0))
        : const Interval(0.0, 0.48, curve: Curves.easeOutCubic);
    return _fromTop + ((_toTop - _fromTop) * curve.transform(raw));
  }

  double get _currentBottomEdge {
    final raw = _controller.value;
    final fromBottom = _fromTop + _pillHeight;
    final toBottom = _toTop + _pillHeight;
    final movingDown = _toTop >= _fromTop;
    final curve = movingDown
        ? const Interval(0.0, 0.48, curve: Curves.easeOutCubic)
        : const Interval(0.14, 1.0, curve: Cubic(0.28, 1.32, 0.52, 1.0));
    return fromBottom + ((toBottom - fromBottom) * curve.transform(raw));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final top = _currentTopEdge;
        final bottom = _currentBottomEdge;
        final height = (bottom - top).clamp(36.0, _pillHeight * 3.2);
        final stretchRatio = height / _pillHeight;
        final scaleX = (1.0 / math.sqrt(stretchRatio)).clamp(0.84, 1.07);
        return Positioned(
          top: top,
          left: 0,
          width: widget.pillWidth,
          height: height,
          child: Transform.scale(
            scaleX: scaleX,
            scaleY: 1.0,
            alignment: Alignment.center,
            child: child!,
          ),
        );
      },
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.34),
                Colors.white.withValues(alpha: 0.14),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.54),
              width: 1.2,
            ),
            borderRadius: BorderRadius.circular(22.0),
            boxShadow: [
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.18),
                blurRadius: 22,
                spreadRadius: -2,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RailDestination extends StatefulWidget {
  const _RailDestination({
    required this.destination,
    required this.extended,
    required this.pillWidth,
    required this.revealProgress,
    required this.selected,
    required this.onTap,
  });

  final _AppDestination destination;
  final bool extended;
  final double pillWidth;
  final double revealProgress;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_RailDestination> createState() => _RailDestinationState();
}

class _RailDestinationState extends State<_RailDestination> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final destination = widget.destination;
    final selected = widget.selected;
    final extended = widget.extended;
    final onTap = widget.onTap;
    final revealProgress = widget.revealProgress;
    final pillWidth = widget.pillWidth;

    final item = Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: selected ? 1.0 : 0.0),
        duration: AppMotion.responsive(context, AppMotion.fast),
        curve: PeekCurves.spatialEnter,
        builder: (context, selection, child) {
          final hoverAlpha = _isHovered ? 0.95 : 0.68;
          final foreground = Color.lerp(
            Colors.white.withValues(alpha: hoverAlpha),
            Colors.white,
            selection,
          );
          final textHoverAlpha = _isHovered ? 0.95 : 0.72;
          final textColor = Color.lerp(
            Colors.white.withValues(alpha: textHoverAlpha),
            Colors.white,
            selection,
          );

          return Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: pillWidth,
              height: 44,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Circular glass hover indicator matching selected pill geometry (r=22)
                  Positioned.fill(
                    child: AnimatedOpacity(
                      key: ValueKey('sidebar-destination-hover-${destination.label}'),
                      opacity: (_isHovered && !selected) ? 1.0 : 0.0,
                      duration: AppMotion.responsive(context, AppMotion.fast),
                      curve: Curves.easeOutCubic,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Colors.white.withValues(alpha: 0.22),
                                Colors.white.withValues(alpha: 0.08),
                              ],
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.44),
                              width: 1.1,
                            ),
                            borderRadius: BorderRadius.circular(22.0),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.white.withValues(alpha: 0.12),
                                blurRadius: 16,
                                spreadRadius: -1,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Bounded interactive Material and InkWell
                  Positioned.fill(
                    child: Material(
                      key: ValueKey('sidebar-destination-${destination.label}'),
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(22.0),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onTap,
                        onHover: (hovered) {
                          if (_isHovered != hovered) {
                            setState(() => _isHovered = hovered);
                          }
                        },
                        borderRadius: BorderRadius.circular(22.0),
                        hoverColor: Colors.transparent,
                        splashColor: Colors.white.withValues(alpha: 0.12),
                        highlightColor: Colors.transparent,
                        child: OverflowBox(
                          alignment: Alignment.centerLeft,
                          minWidth: 192,
                          maxWidth: 192,
                          minHeight: 44,
                          maxHeight: 44,
                          child: Row(
                            children: [
                              SizedBox(
                                width: 44,
                                child: Center(
                                  child: Transform.scale(
                                    scale: 1 + (0.08 * selection),
                                    child: Icon(
                                      selected
                                          ? destination.selectedIcon
                                          : destination.icon,
                                      color: foreground,
                                      size: 22,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _RailReveal(
                                  progress: revealProgress,
                                  child: Text(
                                    destination.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.clip,
                                    style: TextStyle(
                                      color: textColor,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    return extended ? item : Tooltip(message: destination.label, child: item);
  }
}

class _RailBrand extends StatelessWidget {
  const _RailBrand({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 16, 12, 10),
      child: SizedBox(
        height: 54,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _BrandMark(),
            const SizedBox(width: 12),
            Expanded(
              child: _RailReveal(
                progress: progress,
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PEeK',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'PRIVATE CINEMA',
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(
                        color: Colors.white70,
                        fontFamily: 'Cascadia Mono',
                        fontSize: 9,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'PEeK',
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const RadialGradient(
            center: Alignment(-0.3, -0.3),
            radius: 0.9,
            colors: [Colors.white, Color(0xFFBAE6FD), Color(0xFF60A5FA)],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.85),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.28),
              blurRadius: 18,
            ),
          ],
        ),
        child: const Icon(
          Icons.play_arrow_rounded,
          color: Color(0xFF0A0F1D),
          size: 26,
        ),
      ),
    );
  }
}

class _RailToggle extends StatelessWidget {
  const _RailToggle({
    required this.extended,
    required this.revealProgress,
    required this.enabled,
    required this.onPressed,
  });

  final bool extended;
  final double revealProgress;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tooltip = enabled
        ? extended
              ? '收起侧栏（Ctrl+B）'
              : '展开侧栏（Ctrl+B）'
        : '窗口加宽后可展开侧栏';
    final button = AnimatedRotation(
      turns: extended ? 0.5 : 0,
      duration: AppMotion.responsive(context, AppMotion.standard),
      curve: Curves.easeOutBack,
      child: IconButton(
        key: const ValueKey('sidebar-toggle'),
        onPressed: enabled ? onPressed : null,
        tooltip: tooltip,
        icon: const Icon(Icons.keyboard_double_arrow_right_rounded),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          button,
          const SizedBox(width: 8),
          Expanded(
            child: _RailReveal(
              progress: revealProgress,
              child: Text(
                '收起侧栏',
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

double _motionInterval(double value, double begin, double end) {
  return ((value - begin) / (end - begin)).clamp(0.0, 1.0).toDouble();
}

class _RailReveal extends StatelessWidget {
  const _RailReveal({required this.progress, required this.child});

  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (progress <= 0) return const SizedBox.shrink();
    return Opacity(
      opacity: progress,
      child: Transform.translate(
        offset: Offset(-10 * (1 - progress), 0),
        child: Transform.scale(
          scale: 0.98 + (0.02 * progress),
          alignment: Alignment.centerLeft,
          child: child,
        ),
      ),
    );
  }
}

class _TopCommandBar extends StatelessWidget {
  const _TopCommandBar({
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
  });

  final bool compact;
  final double screenWidth;
  final bool extendedRail;
  final _AppDestination destination;
  final DiscoveredServer? server;
  final AuthenticatedServer? account;
  final GlobalKey<TopSearchBarState> searchBarKey;
  final VoidCallback onAccount;
  final VoidCallback onShortcuts;
  final bool isRouteTransitioning;

  @override
  Widget build(BuildContext context) {
    final horizontalMargin = compact ? 0.0 : 18.0;
    final captionMargin = defaultTargetPlatform == TargetPlatform.windows
        ? AppChrome.windowControlsWidth + 10.0
        : 0.0;
    final compactSearch = compact || (extendedRail && screenWidth < 1180);
    final denseHeading = compact || screenWidth < 1080;

    return Container(
      key: const ValueKey('top-command-bar'),
      margin: EdgeInsets.fromLTRB(horizontalMargin, 0, captionMargin, 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.18),
            Colors.white.withValues(alpha: 0.06),
          ],
        ),
        borderRadius: AppRadius.borderRadius,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.32),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: AppRadius.borderRadius,
        child: Stack(
          children: [
            if (!isRouteTransitioning)
              Positioned.fill(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 34, sigmaY: 34),
                  child: const SizedBox.expand(),
                ),
              ),
            SizedBox(
              height: 54,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14),
                child: Row(
                  children: [
                    Expanded(
                      child: _TopDestinationHeading(
                        destination: destination,
                        dense: denseHeading,
                      ),
                    ),
                    TopSearchBar(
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
                                  color: Colors.white.withValues(alpha: 0.28),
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
          ],
        ),
      ),
    );
  }
}

class _TopDestinationHeading extends StatelessWidget {
  const _TopDestinationHeading({
    required this.destination,
    this.dense = false,
  });

  final _AppDestination destination;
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

class _HomePage extends StatelessWidget {
  const _HomePage({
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final leftPadding = constraints.maxWidth < 720 ? 0.0 : 32.0;
        return PeekSmoothScroll(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(leftPadding, 32, 0, 0),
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
              borderRadius: BorderRadius.circular(12),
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
        borderRadius: BorderRadius.circular(8),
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
            colors: [
              AppColors.indigo.withValues(alpha: 0.17),
              Colors.transparent,
            ],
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
                borderRadius: BorderRadius.circular(13),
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

class _AppDestination {
  const _AppDestination(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class _RailSectionDivider extends StatelessWidget {
  const _RailSectionDivider({
    required this.extended,
    required this.progress,
    required this.label,
  });

  final bool extended;
  final double progress;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 16,
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: (14.0 - (4.0 * progress)).clamp(8.0, 14.0),
          ),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 1,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.white.withValues(alpha: 0.25),
                        if (extended)
                          Colors.white.withValues(alpha: 0.12)
                        else
                          Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              if (progress > 0.45) ...[
                const SizedBox(width: 8),
                _RailReveal(
                  progress: _motionInterval(progress, 0.45, 0.85),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                      color: Colors.white.withValues(alpha: 0.45),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    height: 1,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.12),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactBottomNav extends StatelessWidget {
  const _CompactBottomNav({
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

class _MoreDestinationsSheet extends StatelessWidget {
  const _MoreDestinationsSheet({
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
        blur: 28,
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
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w600,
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

class _KeyboardShortcutsDialog extends StatelessWidget {
  const _KeyboardShortcutsDialog();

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
            blur: 28,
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
                                          color: Colors.white
                                              .withValues(alpha: 0.05),
                                          borderRadius: AppRadius.borderCard,
                                          border: Border.all(
                                            color: Colors.white
                                                .withValues(alpha: 0.14),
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
                                                  color: const Color(
                                                    0xFF60A5FA,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  section.title,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight:
                                                        FontWeight.w700,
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
                                                    _KeycapBadge(item.$1),
                                                    const SizedBox(width: 10),
                                                    Expanded(
                                                      child: Text(
                                                        item.$2,
                                                        style: const TextStyle(
                                                          fontSize: 12.5,
                                                          color:
                                                              Colors.white70,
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

typedef _KeycapBadge = PeekKeycapBadge;

class _OfflineStatusBanner extends StatelessWidget {
  const _OfflineStatusBanner({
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
        color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.38),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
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
              color: const Color(0xFFF59E0B).withValues(alpha: 0.22),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.wifi_off_rounded,
              size: 15,
              color: Color(0xFFFBBF24),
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
                color: Color(0xFFFBBF24),
              ),
            )
          else
            TextButton.icon(
              key: const ValueKey('server-offline-retry-btn'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFFBBF24),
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
              borderRadius: BorderRadius.circular(12),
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
