import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:embyplayer/src/app/app.dart';
import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/core/network/network_providers.dart';
import 'package:embyplayer/src/core/network/session_expiry_coordinator.dart';
import 'package:embyplayer/src/core/storage/search_history_store.dart';
import 'package:embyplayer/src/core/storage/secure_token_store.dart';
import 'package:embyplayer/src/features/player/data/playback_settings_store.dart';
import 'package:embyplayer/src/features/servers/data/media_library_service.dart';
import 'package:embyplayer/src/features/servers/data/server_authentication_service.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('collapses the desktop sidebar and opens favorites', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final account = _account();
    final library = _ShellLibraryService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serverAuthenticationProvider.overrideWithValue(
            _ShellAuthenticationService(account),
          ),
          mediaLibraryProvider.overrideWithValue(library),
          searchHistoryStoreProvider.overrideWithValue(
            MemorySearchHistoryStore(),
          ),
          playbackSettingsStoreProvider.overrideWithValue(
            MemoryPlaybackSettingsStore(),
          ),
        ],
        child: const EmbyPlayerApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PRIVATE CINEMA'), findsOneWidget);
    final topBar = tester.element(
      find.byKey(const ValueKey('top-command-bar')),
    );
    expect(find.byKey(const ValueKey('top-destination-title')), findsOneWidget);
    expect(find.text('CURRENT VIEW'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('app-sidebar'))).width,
      224,
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('main-content-pane'))).dx,
      224,
    );
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pump();
    expect(
      tester.getSize(find.byKey(const ValueKey('app-sidebar'))).width,
      224,
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('main-content-pane'))).dx,
      224,
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      tester.getSize(find.byKey(const ValueKey('app-sidebar'))).width,
      inExclusiveRange(80, 224),
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('main-content-pane'))).dx,
      inExclusiveRange(80, 224),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const ValueKey('app-sidebar'))).width, 80);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('main-content-pane'))).dx,
      80,
    );
    expect(find.text('PRIVATE CINEMA'), findsNothing);

    await tester.tap(find.byIcon(Icons.favorite_border_rounded));
    await tester.pumpAndSettle();

    expect(
      tester.element(find.byKey(const ValueKey('top-command-bar'))),
      same(topBar),
    );
    expect(find.text('收藏').first, findsOneWidget);
    expect(find.text('我的收藏'), findsOneWidget);
    expect(find.text('收藏影片'), findsOneWidget);
    expect(library.favoriteRequests, 1);

    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pump();
    expect(tester.getSize(find.byKey(const ValueKey('app-sidebar'))).width, 80);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('main-content-pane'))).dx,
      80,
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester.getSize(find.byKey(const ValueKey('app-sidebar'))).width,
      inExclusiveRange(80, 224),
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('main-content-pane'))).dx,
      inExclusiveRange(80, 224),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const ValueKey('app-sidebar'))).width,
      224,
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('main-content-pane'))).dx,
      224,
    );
    expect(find.text('PRIVATE CINEMA'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens search dropdown and searches from top search bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final account = _account();
    final library = _ShellLibraryService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serverAuthenticationProvider.overrideWithValue(
            _ShellAuthenticationService(account),
          ),
          mediaLibraryProvider.overrideWithValue(library),
          searchHistoryStoreProvider.overrideWithValue(
            MemorySearchHistoryStore(),
          ),
          playbackSettingsStoreProvider.overrideWithValue(
            MemoryPlaybackSettingsStore(),
          ),
        ],
        child: const EmbyPlayerApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(library.libraryRequests, 1);

    final searchField = find.byKey(const ValueKey('top-search-field'));
    expect(searchField, findsOneWidget);

    await tester.tap(searchField);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-dropdown-panel')), findsOneWidget);

    await tester.enterText(searchField, '保留现场');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(find.text('保留现场的结果'), findsOneWidget);
    expect(library.searchRequests, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens the actors destination and keeps its state', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final account = _account();
    final library = _ShellLibraryService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serverAuthenticationProvider.overrideWithValue(
            _ShellAuthenticationService(account),
          ),
          mediaLibraryProvider.overrideWithValue(library),
          searchHistoryStoreProvider.overrideWithValue(
            MemorySearchHistoryStore(),
          ),
          playbackSettingsStoreProvider.overrideWithValue(
            MemoryPlaybackSettingsStore(),
          ),
        ],
        child: const EmbyPlayerApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('演员'));
    await tester.pumpAndSettle();

    expect(find.text('演员列表'), findsOneWidget);
    expect(find.text('演员甲'), findsOneWidget);
    expect(library.actorRequests, 1);

    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('演员'));
    await tester.pumpAndSettle();

    expect(find.text('演员甲'), findsOneWidget);
    expect(library.actorRequests, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switches to actors with Ctrl+5', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final account = _account();
    final library = _ShellLibraryService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serverAuthenticationProvider.overrideWithValue(
            _ShellAuthenticationService(account),
          ),
          mediaLibraryProvider.overrideWithValue(library),
          searchHistoryStoreProvider.overrideWithValue(
            MemorySearchHistoryStore(),
          ),
          playbackSettingsStoreProvider.overrideWithValue(
            MemoryPlaybackSettingsStore(),
          ),
        ],
        child: const EmbyPlayerApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.digit5);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(find.text('演员列表'), findsOneWidget);
    expect(library.actorRequests, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders six destinations in the compact bottom navigation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final account = _account();
    final library = _ShellLibraryService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serverAuthenticationProvider.overrideWithValue(
            _ShellAuthenticationService(account),
          ),
          mediaLibraryProvider.overrideWithValue(library),
          searchHistoryStoreProvider.overrideWithValue(
            MemorySearchHistoryStore(),
          ),
          playbackSettingsStoreProvider.overrideWithValue(
            MemoryPlaybackSettingsStore(),
          ),
        ],
        child: const EmbyPlayerApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('演员'));
    await tester.pumpAndSettle();

    expect(find.text('演员列表'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'renders account status without invalid downward arrow and navigates to server settings',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final account = _account();
      final library = _ShellLibraryService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serverAuthenticationProvider.overrideWithValue(
              _ShellAuthenticationService(account),
            ),
            mediaLibraryProvider.overrideWithValue(library),
            searchHistoryStoreProvider.overrideWithValue(
              MemorySearchHistoryStore(),
            ),
            playbackSettingsStoreProvider.overrideWithValue(
              MemoryPlaybackSettingsStore(),
            ),
          ],
          child: const EmbyPlayerApp(),
        ),
      );
      await tester.pumpAndSettle();

      final accountStatusFinder = find.byKey(
        const ValueKey('top-account-status'),
      );
      expect(accountStatusFinder, findsOneWidget);
      expect(
        find.descendant(of: accountStatusFinder, matching: find.text('Alex')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: accountStatusFinder,
          matching: find.byIcon(Icons.keyboard_arrow_down_rounded),
        ),
        findsNothing,
      );

      await tester.tap(accountStatusFinder);
      await tester.pumpAndSettle();

      expect(find.text('服务器'), findsWidgets);
    },
  );

  testWidgets(
    'sidebar destination hover is circular (44x44) in collapsed rail and stadium pill (192x44) in extended rail',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final account = _account();
      final library = _ShellLibraryService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serverAuthenticationProvider.overrideWithValue(
              _ShellAuthenticationService(account),
            ),
            mediaLibraryProvider.overrideWithValue(library),
            searchHistoryStoreProvider.overrideWithValue(
              MemorySearchHistoryStore(),
            ),
            playbackSettingsStoreProvider.overrideWithValue(
              MemoryPlaybackSettingsStore(),
            ),
          ],
          child: const EmbyPlayerApp(),
        ),
      );
      await tester.pumpAndSettle();

      // In extended mode, destination width is 192, height is 44
      final mediaLibFinder = find.byKey(
        const ValueKey('sidebar-destination-媒体库'),
      );
      final liquidIndicatorFinder = find.byKey(
        const ValueKey('liquid-rail-indicator'),
      );
      expect(mediaLibFinder, findsOneWidget);
      expect(tester.getSize(mediaLibFinder), const Size(192, 44));
      expect(liquidIndicatorFinder, findsOneWidget);
      expect(tester.getSize(liquidIndicatorFinder).width, 192);

      // Collapse the rail
      await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('app-sidebar'))).width,
        80,
      );

      // In collapsed mode, destination width is strictly 44, height is 44 (perfect circular plate matching selected indicator)
      expect(tester.getSize(mediaLibFinder), const Size(44, 44));
      expect(tester.getSize(liquidIndicatorFinder).width, 44);

      // Empirically test mouse hover over collapsed destination item
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(mediaLibFinder));
      await tester.pumpAndSettle();

      // Verify the circular hover plate is rendered and visible
      final hoverOpacityFinder = find.byKey(
        const ValueKey('sidebar-destination-hover-媒体库'),
      );
      expect(hoverOpacityFinder, findsOneWidget);
      final animatedOpacity = tester.widget<AnimatedOpacity>(
        hoverOpacityFinder,
      );
      expect(animatedOpacity.opacity, 1.0);

      final hoverBoxFinder = find.descendant(
        of: hoverOpacityFinder,
        matching: find.byType(DecoratedBox),
      );
      expect(hoverBoxFinder, findsOneWidget);
      final hoverDec =
          tester.widget<DecoratedBox>(hoverBoxFinder).decoration
              as BoxDecoration;
      expect(hoverDec.borderRadius, BorderRadius.circular(22.0));

      // Move mouse away to un-hover
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      final unhoveredOpacity = tester.widget<AnimatedOpacity>(
        hoverOpacityFinder,
      );
      expect(unhoveredOpacity.opacity, 0.0);
      await mouse.removePointer();

      // Re-expand the rail
      await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('app-sidebar'))).width,
        224,
      );
      expect(tester.getSize(mediaLibFinder), const Size(192, 44));
      expect(tester.getSize(liquidIndicatorFinder).width, 192);
    },
  );

  testWidgets('opens keyboard shortcuts dialog and dismisses with Esc', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final account = _account();
    final library = _ShellLibraryService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serverAuthenticationProvider.overrideWithValue(
            _ShellAuthenticationService(account),
          ),
          mediaLibraryProvider.overrideWithValue(library),
          searchHistoryStoreProvider.overrideWithValue(
            MemorySearchHistoryStore(),
          ),
          playbackSettingsStoreProvider.overrideWithValue(
            MemoryPlaybackSettingsStore(),
          ),
        ],
        child: const EmbyPlayerApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Tap the keyboard shortcuts icon in top command bar
    final keyboardIconFinder = find.byTooltip('键盘快捷键（? / F1）');
    expect(keyboardIconFinder, findsOneWidget);
    await tester.tap(keyboardIconFinder);
    await tester.pumpAndSettle();

    expect(find.text('PEeK 键盘操作与快捷键速查'), findsOneWidget);
    expect(find.text('页面与导航'), findsOneWidget);
    expect(find.text('播放器快捷控制'), findsOneWidget);

    // Press Esc to dismiss
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('PEeK 键盘操作与快捷键速查'), findsNothing);
  });

  testWidgets(
    'opens more destinations bottom sheet in compact layout and navigates',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final account = _account();
      final library = _ShellLibraryService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serverAuthenticationProvider.overrideWithValue(
              _ShellAuthenticationService(account),
            ),
            mediaLibraryProvider.overrideWithValue(library),
            searchHistoryStoreProvider.overrideWithValue(
              MemorySearchHistoryStore(),
            ),
            playbackSettingsStoreProvider.overrideWithValue(
              MemoryPlaybackSettingsStore(),
            ),
          ],
          child: const EmbyPlayerApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Tap '更多' in the compact bottom navigation bar
      final moreFinder = find.text('更多');
      expect(moreFinder, findsOneWidget);
      await tester.tap(moreFinder);
      await tester.pumpAndSettle();

      expect(find.text('功能与管理'), findsOneWidget);
      expect(find.text('播放仪表盘'), findsOneWidget);
      expect(find.text('下载管理'), findsOneWidget);
      expect(find.text('设置与账户'), findsOneWidget);

      // Select '设置与账户'
      await tester.tap(find.text('设置与账户'));
      await tester.pumpAndSettle();

      // Sheet is closed and navigated to settings
      expect(find.text('功能与管理'), findsNothing);
      expect(find.text('服务器'), findsWidgets);
    },
  );

  testWidgets(
    'displays ambient offline banner when server connection is lost and dismisses on user action',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final account = _account();
      final library = _ShellLibraryService();
      final connectivity = ServerConnectivityCoordinator();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serverAuthenticationProvider.overrideWithValue(
              _ShellAuthenticationService(account),
            ),
            mediaLibraryProvider.overrideWithValue(library),
            serverConnectivityProvider.overrideWithValue(connectivity),
            searchHistoryStoreProvider.overrideWithValue(
              MemorySearchHistoryStore(),
            ),
            playbackSettingsStoreProvider.overrideWithValue(
              MemoryPlaybackSettingsStore(),
            ),
          ],
          child: const EmbyPlayerApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Initially online - no banner
      expect(find.byKey(const ValueKey('server-offline-banner')), findsNothing);

      // Report offline
      connectivity.reportOffline();
      await tester.pumpAndSettle();

      // Banner should be visible with server name
      expect(
        find.byKey(const ValueKey('server-offline-banner')),
        findsOneWidget,
      );
      expect(find.textContaining('与媒体服务器「客厅服务器」连接中断'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('server-offline-retry-btn')),
        findsOneWidget,
      );

      // Dismiss banner via close button
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('server-offline-banner')), findsNothing);

      // Reporting online then offline re-surfaces banner
      connectivity.reportOnline();
      await tester.pumpAndSettle();
      connectivity.reportOffline();
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('server-offline-banner')),
        findsOneWidget,
      );

      // Reporting online automatically dismisses banner
      connectivity.reportOnline();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('server-offline-banner')), findsNothing);
    },
  );

  testWidgets(
    'retries subpath server health endpoint with appendPath and refreshes failed home feed',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final subpathAccount = AuthenticatedServer(
        server: DiscoveredServer(
          kind: ServerKind.emby,
          name: '子路径服务器',
          version: '4.8.0.0',
          serverId: 'server-subpath',
          apiBaseUri: Uri.parse('http://192.168.1.20:8096/emby'),
        ),
        userId: 'user-id',
        userName: 'Alex',
        deviceId: 'device-id',
        accessToken: 'secret-token',
      );
      final library = _ShellLibraryService();
      final connectivity = ServerConnectivityCoordinator();
      addTearDown(connectivity.dispose);
      final probedUris = <Uri>[];
      final fakeDio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              probedUris.add(options.uri);
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: options,
                  statusCode: 200,
                  data: const {'ServerName': '子路径服务器'},
                ),
              );
            },
          ),
        );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(fakeDio),
            serverAuthenticationProvider.overrideWithValue(
              _ShellAuthenticationService(subpathAccount),
            ),
            mediaLibraryProvider.overrideWithValue(library),
            serverConnectivityProvider.overrideWithValue(connectivity),
            searchHistoryStoreProvider.overrideWithValue(
              MemorySearchHistoryStore(),
            ),
            playbackSettingsStoreProvider.overrideWithValue(
              MemoryPlaybackSettingsStore(),
            ),
          ],
          child: const EmbyPlayerApp(),
        ),
      );
      await tester.pumpAndSettle();

      connectivity.reportOffline();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('server-offline-retry-btn')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('server-offline-retry-btn')));
      await tester.pumpAndSettle();

      expect(probedUris, isNotEmpty);
      expect(probedUris.single.path, '/emby/System/Info/Public');
      expect(find.byKey(const ValueKey('server-offline-banner')), findsNothing);
    },
  );

  testWidgets(
    'logs out active session and acknowledges expiry event when sessionExpiryProvider fires',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final account = _account();
      final authService = _ShellAuthenticationService(account);
      final library = _ShellLibraryService();
      final expiryCoordinator = SessionExpiryCoordinator();
      addTearDown(expiryCoordinator.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serverAuthenticationProvider.overrideWithValue(authService),
            mediaLibraryProvider.overrideWithValue(library),
            sessionExpiryProvider.overrideWithValue(expiryCoordinator),
            searchHistoryStoreProvider.overrideWithValue(
              MemorySearchHistoryStore(),
            ),
            playbackSettingsStoreProvider.overrideWithValue(
              MemoryPlaybackSettingsStore(),
            ),
          ],
          child: const EmbyPlayerApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('connection-home')), findsNothing);

      expiryCoordinator.notify(account.accessToken);
      await tester.pumpAndSettle();

      expect(authService.loggedOutCount, 1);
      expect(find.byKey(const ValueKey('connection-home')), findsOneWidget);
      expect(find.text('登录已失效，请重新登录服务器。'), findsOneWidget);
    },
  );

  testWidgets(
    'floats top command bar over full-bleed scrolling content without clipping seam',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final account = _account();
      final authService = _ShellAuthenticationService(account);
      final library = _HeroShellLibraryService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serverAuthenticationProvider.overrideWithValue(authService),
            mediaLibraryProvider.overrideWithValue(library),
            searchHistoryStoreProvider.overrideWithValue(
              MemorySearchHistoryStore(),
            ),
            playbackSettingsStoreProvider.overrideWithValue(
              MemoryPlaybackSettingsStore(),
            ),
          ],
          child: const EmbyPlayerApp(),
        ),
      );
      await tester.pumpAndSettle();

      final topBarFinder = find.byKey(const ValueKey('top-command-bar'));
      final pageViewFinder = find.byKey(const ValueKey('main-page-view'));
      final heroFinder = find.byKey(const ValueKey('home-hero'));
      expect(topBarFinder, findsOneWidget);
      expect(pageViewFinder, findsOneWidget);
      expect(heroFinder, findsOneWidget);

      expect(
        tester.getTopLeft(pageViewFinder).dy,
        tester.getTopLeft(topBarFinder).dy,
      );
      expect(tester.getSize(topBarFinder).height, 54.0);
      expect(tester.getTopLeft(heroFinder).dy, greaterThanOrEqualTo(58.0));

      final scrollViewFinder = find.byKey(
        const PageStorageKey('authenticated-home-scroll-view'),
      );
      final scrollable = Scrollable.of(tester.element(heroFinder));
      scrollable.position.jumpTo(180.0);
      await tester.pumpAndSettle();

      expect(scrollViewFinder, findsOneWidget);
      expect(tester.getTopLeft(heroFinder).dy, lessThan(54.0));
      expect(tester.takeException(), isNull);
    },
  );
}

class _HeroShellLibraryService extends _ShellLibraryService {
  @override
  Future<List<MediaItem>> getRecommendations(
    AuthenticatedServer account, {
    int limit = 6,
    bool forceRefresh = false,
  }) async => const [
    MediaItem(
      id: 'hero-1',
      name: 'Hero Odyssey',
      kind: MediaItemKind.movie,
      productionYear: 2026,
    ),
  ];

  @override
  Future<List<MediaItem>> getLatestMovies(
    AuthenticatedServer account, {
    int limit = 18,
    String? parentId,
    bool forceRefresh = false,
  }) async => [
    for (var i = 0; i < 8; i++)
      MediaItem(
        id: 'movie-$i',
        name: 'Movie $i',
        kind: MediaItemKind.movie,
        productionYear: 2020 + i,
      ),
  ];

  @override
  Future<List<MediaItem>> getLatestEpisodes(
    AuthenticatedServer account, {
    int limit = 18,
    bool forceRefresh = false,
  }) async => [
    for (var i = 0; i < 8; i++)
      MediaItem(
        id: 'ep-$i',
        name: 'Episode $i',
        kind: MediaItemKind.episode,
        seriesName: 'Series $i',
      ),
  ];
}

class _ShellAuthenticationService extends ServerAuthenticationService {
  _ShellAuthenticationService(this.account) : super(Dio(), SecureTokenStore());

  final AuthenticatedServer account;
  bool _signedIn = true;
  int loggedOutCount = 0;

  @override
  Future<ServerAccountState> restoreSessionState() async {
    return ServerAccountState(
      accounts: [
        ServerAccountEntry(
          profile: ServerProfile.fromSession(account),
          session: _signedIn ? account : null,
        ),
      ],
      activeSession: _signedIn ? account : null,
    );
  }

  @override
  Future<void> logout(AuthenticatedServer account) async {
    loggedOutCount += 1;
    _signedIn = false;
  }
}

class _ShellLibraryService extends MediaLibraryService {
  _ShellLibraryService() : super(Dio());

  int libraryRequests = 0;
  int searchRequests = 0;
  int favoriteRequests = 0;
  int actorRequests = 0;

  @override
  Future<List<MediaItem>> getLibraries(
    AuthenticatedServer account, {
    bool forceRefresh = false,
  }) async {
    libraryRequests += 1;
    return const [
      MediaItem(
        id: 'library',
        name: '电影',
        kind: MediaItemKind.folder,
        collectionType: 'movies',
      ),
    ];
  }

  @override
  Future<MediaPage> getItems(
    AuthenticatedServer account, {
    String? parentId,
    String? collectionType,
    int startIndex = 0,
    int limit = 60,
    MediaLibrarySort sort = MediaLibrarySort.nameAscending,
    MediaLibraryKindFilter kind = MediaLibraryKindFilter.all,
    MediaLibraryStatusFilter status = MediaLibraryStatusFilter.all,
    MediaResolutionFilter resolution = MediaResolutionFilter.all,
    double? minCommunityRating,
    int? productionYear,
    String? tag,
    List<String>? tags,
    bool collapseBoxSets = false,
    bool forceRefresh = false,
  }) async {
    return const MediaPage(items: [], totalRecordCount: 0, nextStartIndex: 0);
  }

  @override
  Future<MediaPage> getFavoriteItems(
    AuthenticatedServer account, {
    int startIndex = 0,
    int limit = 60,
    bool forceRefresh = false,
  }) async {
    favoriteRequests += 1;
    return const MediaPage(
      items: [
        MediaItem(
          id: 'favorite',
          name: '收藏影片',
          kind: MediaItemKind.movie,
          favorite: true,
        ),
      ],
      totalRecordCount: 1,
      nextStartIndex: 1,
    );
  }

  @override
  Future<MediaPage> getActors(
    AuthenticatedServer account, {
    String? parentId,
    int startIndex = 0,
    int limit = 60,
    bool forceRefresh = false,
  }) async {
    actorRequests += 1;
    return const MediaPage(
      items: [
        MediaItem(id: 'actor-a', name: '演员甲', kind: MediaItemKind.person),
        MediaItem(id: 'actor-b', name: '演员乙', kind: MediaItemKind.person),
      ],
      totalRecordCount: 2,
      nextStartIndex: 2,
    );
  }

  @override
  Future<MediaPage> search(
    AuthenticatedServer account, {
    required String query,
    MediaSearchScope scope = MediaSearchScope.all,
    int startIndex = 0,
    int limit = 40,
    bool forceRefresh = false,
  }) async {
    searchRequests += 1;
    return MediaPage(
      items: [
        MediaItem(id: 'result', name: '$query的结果', kind: MediaItemKind.movie),
      ],
      totalRecordCount: 1,
      nextStartIndex: 1,
    );
  }

  @override
  Future<List<MediaItem>> getRecommendations(
    AuthenticatedServer account, {
    int limit = 6,
    bool forceRefresh = false,
  }) async => const [];

  @override
  Future<List<MediaItem>> getResumeItems(
    AuthenticatedServer account, {
    int limit = 18,
    bool forceRefresh = false,
    bool excludeActiveSessions = true,
  }) async => const [];

  @override
  Future<List<MediaItem>> getLatestMovies(
    AuthenticatedServer account, {
    int limit = 18,
    String? parentId,
    bool forceRefresh = false,
  }) async => const [];

  @override
  Future<List<MediaItem>> getLatestEpisodes(
    AuthenticatedServer account, {
    int limit = 18,
    bool forceRefresh = false,
  }) async => const [];
}

AuthenticatedServer _account() {
  return AuthenticatedServer(
    server: DiscoveredServer(
      kind: ServerKind.jellyfin,
      name: '客厅服务器',
      version: '10.11.6',
      serverId: 'server-id',
      apiBaseUri: Uri.parse('http://192.168.1.20:8096'),
    ),
    userId: 'user-id',
    userName: 'Alex',
    deviceId: 'device-id',
    accessToken: 'secret-token',
  );
}
