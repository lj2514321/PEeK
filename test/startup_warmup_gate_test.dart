import 'dart:async';

import 'package:dio/dio.dart';
import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/app/peek_warmup_gate.dart';
import 'package:embyplayer/src/app/shell/home_shell.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/network/network_providers.dart';
import 'package:embyplayer/src/core/storage/search_history_store.dart';
import 'package:embyplayer/src/core/storage/secure_token_store.dart';
import 'package:embyplayer/src/features/home/data/home_feed_service.dart';
import 'package:embyplayer/src/features/home/domain/home_feed.dart';
import 'package:embyplayer/src/features/local_library/data/local_media_library_service.dart';
import 'package:embyplayer/src/features/local_library/data/local_media_library_store.dart';
import 'package:embyplayer/src/features/player/data/playback_settings_store.dart';
import 'package:embyplayer/src/features/servers/data/media_library_service.dart';
import 'package:embyplayer/src/features/servers/data/server_authentication_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'shows startup loading page while preloading data and reveals populated home without skeleton flash',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final account = AuthenticatedServer(
        server: DiscoveredServer(
          kind: ServerKind.emby,
          name: 'LivingRoom Emby',
          version: '4.8.0',
          serverId: 'srv-1',
          apiBaseUri: Uri.parse('https://emby.example.com/emby/'),
        ),
        userId: 'user-1',
        userName: 'Alex',
        deviceId: 'dev-1',
        accessToken: 'tok-1',
      );

      final sessionCompleter = Completer<ServerAccountState>();
      final feedCompleter = Completer<HomeFeed>();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serverAuthenticationProvider.overrideWithValue(
              _DeferredAuthService(sessionCompleter.future),
            ),
            localMediaLibraryProvider.overrideWithValue(
              LocalMediaLibraryService(MemoryLocalMediaLibraryStore()),
            ),
            playbackSettingsStoreProvider.overrideWithValue(
              MemoryPlaybackSettingsStore(),
            ),
            searchHistoryStoreProvider.overrideWithValue(
              MemorySearchHistoryStore(),
            ),
            mediaLibraryProvider.overrideWithValue(_StubMediaLibraryService()),
            homeFeedProvider.overrideWithValue(
              _DeferredHomeFeedService(feedCompleter.future),
            ),
          ],
          child: MaterialApp(
            home: PeekWarmupGate(
              bypassInTests: false,
              minSplashDuration: Duration.zero,
              child: const HomeShell(),
            ),
          ),
        ),
      );

      // Frame 0: Startup loading page must be shown while HomeShell is not yet mounted.
      await tester.pump();
      expect(
        find.byKey(const ValueKey('startup-loading-page')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('startup-progress-bar')),
        findsOneWidget,
      );
      expect(find.byType(HomeShell), findsNothing);

      // Complete session hydration -> splash transitions into media data preload stage.
      sessionCompleter.complete(
        ServerAccountState(
          activeSession: account,
          accounts: [
            ServerAccountEntry(
              profile: ServerProfile.fromSession(account),
              session: account,
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey('startup-loading-page')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('startup-account-badge')),
        findsOneWidget,
      );
      expect(find.text('LivingRoom Emby · Alex'), findsOneWidget);
      expect(find.byType(HomeShell), findsNothing);

      // Complete HomeFeed preload -> gate commits data, mounts hydrated HomeShell,
      // and transitions smoothly without ever showing HomeHeroSkeleton.
      feedCompleter.complete(
        HomeFeed(
          dailyRecommendations: const HomeFeedSection(
            items: [
              MediaItem(
                id: 'hero-preloaded-1',
                name: 'Preloaded Odyssey',
                kind: MediaItemKind.movie,
                productionYear: 2026,
              ),
            ],
          ),
          continueWatching: const HomeFeedSection(
            items: [
              MediaItem(
                id: 'cw-1',
                name: 'Resumed Show',
                kind: MediaItemKind.episode,
              ),
            ],
          ),
          latestMovies: const HomeFeedLibrarySections(),
          latestEpisodes: const HomeFeedSection(),
        ),
      );

      // Pump past microtasks & endOfFrame into mid-reveal so both the curtain
      // lift and landing page are actively animating before dismantling.
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));
      expect(
        find.byKey(const ValueKey('startup-loading-page')),
        findsOneWidget,
      );
      expect(find.text('Preloaded Odyssey'), findsOneWidget);
      final shellElementBeforeDismantle = tester.element(
        find.byType(HomeShell),
      );

      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('startup-loading-page')), findsNothing);
      expect(
        tester.element(find.byType(HomeShell)),
        same(shellElementBeforeDismantle),
      );
      expect(find.byKey(const ValueKey('home-hero-loading')), findsNothing);
      expect(find.byKey(const ValueKey('connection-home')), findsNothing);
      expect(find.text('Preloaded Odyssey'), findsOneWidget);
      expect(find.text('继续观看'), findsOneWidget);
      expect(find.text('Resumed Show'), findsOneWidget);
    },
  );

  testWidgets(
    'startup loading page still enters connection home cleanly when feed preload fails',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serverAuthenticationProvider.overrideWithValue(
              _DeferredAuthService(Future.value(const ServerAccountState())),
            ),
            localMediaLibraryProvider.overrideWithValue(
              LocalMediaLibraryService(MemoryLocalMediaLibraryStore()),
            ),
            playbackSettingsStoreProvider.overrideWithValue(
              MemoryPlaybackSettingsStore(),
            ),
            searchHistoryStoreProvider.overrideWithValue(
              MemorySearchHistoryStore(),
            ),
            mediaLibraryProvider.overrideWithValue(_StubMediaLibraryService()),
          ],
          child: const MaterialApp(
            home: PeekWarmupGate(
              bypassInTests: false,
              minSplashDuration: Duration.zero,
              child: HomeShell(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('startup-loading-page')), findsNothing);
      expect(find.byKey(const ValueKey('connection-home')), findsOneWidget);
    },
  );
}

class _DeferredAuthService extends ServerAuthenticationService {
  _DeferredAuthService(this._future) : super(Dio(), SecureTokenStore());

  final Future<ServerAccountState> _future;

  @override
  Future<ServerAccountState> restoreSessionState() => _future;
}

class _StubMediaLibraryService extends MediaLibraryService {
  _StubMediaLibraryService() : super(Dio());

  @override
  Future<List<MediaItem>> getLibraries(
    AuthenticatedServer account, {
    bool forceRefresh = false,
  }) async {
    return const [];
  }
}

class _DeferredHomeFeedService extends HomeFeedService {
  _DeferredHomeFeedService(this._future) : super(_StubMediaLibraryService());

  final Future<HomeFeed> _future;

  @override
  Future<HomeFeed> load(
    AuthenticatedServer account, {
    bool forceRefresh = false,
  }) => _future;
}
