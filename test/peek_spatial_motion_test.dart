import 'package:dio/dio.dart';
import 'package:embyplayer/src/app/app_chrome.dart';
import 'package:embyplayer/src/app/app_routes.dart';
import 'package:embyplayer/src/app/theme.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/core/presentation/peek_border_beam.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/core/presentation/peek_subpage_top_bar.dart';
import 'package:embyplayer/src/features/people/data/actor_favorites_store.dart';
import 'package:embyplayer/src/features/people/presentation/actor_favorites_provider.dart';
import 'package:embyplayer/src/features/people/presentation/person_works_page.dart';
import 'package:embyplayer/src/features/servers/data/media_library_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Peek Next-Gen Motion System', () {
    testWidgets('PeekBorderBeam renders child cleanly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: PeekBorderBeam(
                child: const SizedBox(
                  width: 100,
                  height: 40,
                  child: Text('BorderBeamTest'),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('BorderBeamTest'), findsOneWidget);
    });

    test('PeekCurves and PeekSprings have valid physical parameters', () {
      expect(PeekCurves.spatialEnter, isNotNull);
      expect(PeekCurves.depthRecess, isNotNull);
      expect(PeekCurves.jellyStretch, isNotNull);
      expect(PeekCurves.springSnap, isNotNull);
      expect(PeekCurves.cinemaFade, isNotNull);

      expect(PeekSprings.gentle.stiffness, 180.0);
      expect(PeekSprings.snappy.stiffness, 260.0);
      expect(PeekSprings.jelly.stiffness, 220.0);
      expect(PeekSprings.stiff.stiffness, 340.0);
    });

    testWidgets(
      'PeekSpatialPageRoute and TheatricalIrisPageRoute create valid routes',
      (tester) async {
        final spatialRoute = PeekSpatialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('SpatialPage')),
        );
        final irisRoute = TheatricalIrisPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('CinemaPage')),
        );

        // The spatial route travels 0.86 -> 1.0 instead of 0.44 -> 1.0, which
        // needs less time; the reverse is faster so back navigation feels
        // immediate.
        expect(
          spatialRoute.transitionDuration,
          const Duration(milliseconds: 360),
        );
        expect(
          spatialRoute.reverseTransitionDuration,
          const Duration(milliseconds: 260),
        );
        expect(irisRoute.transitionDuration, const Duration(milliseconds: 380));
        expect(
          irisRoute.reverseTransitionDuration,
          const Duration(milliseconds: 280),
        );
      },
    );

    testWidgets('PeekSpringValueBuilder updates smoothly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PeekSpringValueBuilder(
              value: 42.0,
              builder: (context, val) => Text('Val: $val'),
            ),
          ),
        ),
      );

      expect(find.text('Val: 42.0'), findsOneWidget);
    });

    testWidgets(
      'PeekMagneticButton renders child and handles interactions safely',
      (tester) async {
        var tapped = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: PeekMagneticButton(
                  onTap: () => tapped = true,
                  child: const Text('MagneticBtn'),
                ),
              ),
            ),
          ),
        );

        expect(find.text('MagneticBtn'), findsOneWidget);
        await tester.tap(find.text('MagneticBtn'));
        expect(tapped, isTrue);
      },
    );

    testWidgets(
      'PeekCascadingSheet and Stack render content at various depths',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  PeekCascadingSheet(depth: 0, child: Text('ForegroundSheet')),
                  PeekCascadingSheet(depth: 1, child: Text('RecedingSheet')),
                ],
              ),
            ),
          ),
        );

        expect(find.text('ForegroundSheet'), findsOneWidget);
        expect(find.text('RecedingSheet'), findsOneWidget);
      },
    );

    test('PeekCascadingSheetRoute creates valid cascading route', () {
      final route = PeekCascadingSheetRoute<void>(
        builder: (_) => const Scaffold(body: Text('CascadingRoute')),
      );

      expect(route.transitionDuration, const Duration(milliseconds: 320));
      expect(
        route.reverseTransitionDuration,
        const Duration(milliseconds: 240),
      );
      expect(route.barrierDismissible, isTrue);
      expect(route.barrierColor, const Color(0x99000000));
    });

    testWidgets(
      'PeekIndexedTransitionStack keeps exiting tab tickers active until dismissed offstage',
      (tester) async {
        AppMotion.debugOverrideIsTest = false;
        addTearDown(() => AppMotion.debugOverrideIsTest = null);

        var selected = 0;
        late void Function(int) select;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: StatefulBuilder(
              builder: (context, setState) {
                select = (idx) => setState(() => selected = idx);
                return SizedBox(
                  width: 800,
                  height: 600,
                  child: PeekIndexedTransitionStack(
                    index: selected,
                    children: const [Text('TabZero'), Text('TabOne')],
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        TickerMode tickerFor(String label) => tester.widget<TickerMode>(
          find
              .ancestor(
                of: find.text(label, skipOffstage: false),
                matching: find.byType(TickerMode, skipOffstage: false),
              )
              .first,
        );
        Offstage offstageFor(String label) => tester.widget<Offstage>(
          find
              .ancestor(
                of: find.text(label, skipOffstage: false),
                matching: find.byType(Offstage, skipOffstage: false),
              )
              .first,
        );

        expect(tickerFor('TabZero').enabled, isTrue);
        expect(offstageFor('TabZero').offstage, isFalse);
        expect(tickerFor('TabOne').enabled, isFalse);
        expect(offstageFor('TabOne').offstage, isTrue);

        // Switch to tab 1 and advance 60ms (< 180ms exitDuration).
        select(1);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));

        // TabZero is still fading out on screen, so its tickers must remain enabled.
        expect(offstageFor('TabZero').offstage, isFalse);
        expect(tickerFor('TabZero').enabled, isTrue);
        expect(tickerFor('TabOne').enabled, isTrue);

        // Once the exit finishes, TabZero moves offstage and freezes tickers cleanly.
        await tester.pumpAndSettle();
        expect(offstageFor('TabZero').offstage, isTrue);
        expect(tickerFor('TabZero').enabled, isFalse);
        expect(offstageFor('TabOne').offstage, isFalse);
        expect(tickerFor('TabOne').enabled, isTrue);
      },
    );

    testWidgets(
      'stateful transition routes, dialog, theme builder, and cascading sheet recess dispose cleanly',
      (tester) async {
        AppMotion.debugOverrideIsTest = false;
        addTearDown(() => AppMotion.debugOverrideIsTest = null);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: const Scaffold(body: Text('RootHome')),
          ),
        );

        final nav = tester.state<NavigatorState>(find.byType(Navigator));

        // 1. PeekPageRoute push + pop across real animation frames.
        nav.push<void>(
          PeekPageRoute(
            builder: (_) => const Scaffold(body: Text('SharedPage')),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('SharedPage'), findsOneWidget);
        await tester.pumpAndSettle();
        nav.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        await tester.pumpAndSettle();

        // 2. TheatricalIrisPageRoute push + pop across real animation frames.
        nav.push<void>(
          TheatricalIrisPageRoute(
            builder: (_) => const Scaffold(body: Text('IrisPage')),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.text('IrisPage'), findsOneWidget);
        await tester.pumpAndSettle();
        nav.pop();
        await tester.pumpAndSettle();

        // 3. Default MaterialPageRoute using PeekPageTransitionsBuilder.
        nav.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('ThemeRoutePage')),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('ThemeRoutePage'), findsOneWidget);
        await tester.pumpAndSettle();
        nav.pop();
        await tester.pumpAndSettle();

        // 4. peekShowDialog micro-bounce transition.
        final rootCtx = tester.element(find.text('RootHome'));
        peekShowDialog<void>(
          context: rootCtx,
          builder: (_) => const AlertDialog(content: Text('DialogBody')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 90));
        expect(find.text('DialogBody'), findsOneWidget);
        await tester.pumpAndSettle();
        nav.pop();
        await tester.pumpAndSettle();

        // 5. Nested PeekCascadingSheetRoute applies physical scale + offset recess.
        peekShowSheet<void>(
          context: rootCtx,
          builder: (_) => const Center(child: Text('BaseSheet')),
        );
        await tester.pumpAndSettle();
        expect(find.text('BaseSheet'), findsOneWidget);

        peekShowSheet<void>(
          context: rootCtx,
          builder: (_) => const Center(child: Text('TopSheet')),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.text('TopSheet'), findsOneWidget);

        final scaleAncestors = tester.widgetList<Transform>(
          find.ancestor(
            of: find.text('BaseSheet'),
            matching: find.byType(Transform),
          ),
        );
        final hasScaleRecess = scaleAncestors.any(
          (t) => t.transform.storage[0] < 0.99 && t.transform.storage[0] > 0.9,
        );
        final hasVerticalRecess = scaleAncestors.any(
          (t) => t.transform.getTranslation().y < -1.0,
        );
        expect(hasScaleRecess, isTrue);
        expect(hasVerticalRecess, isTrue);

        nav.pop();
        await tester.pumpAndSettle();
        nav.pop();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('AppRoutes uses PeekPageRoute for non-anchored utility pages', (
      tester,
    ) async {
      final pushed = <Route<dynamic>>[];
      final observer = _RecordingObserver(pushed);
      final account = AuthenticatedServer(
        server: DiscoveredServer(
          kind: ServerKind.jellyfin,
          name: 'Test',
          version: '10.10.0',
          serverId: 'srv-1',
          apiBaseUri: Uri.parse('http://127.0.0.1:8096'),
        ),
        userId: 'u1',
        userName: 'tester',
        deviceId: 'd1',
        accessToken: 'tok',
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            navigatorObservers: [observer],
            home: const Scaffold(body: Text('Host')),
          ),
        ),
      );

      final ctx = tester.element(find.text('Host'));
      AppRoutes.openPersonWorks(
        ctx,
        account: account,
        person: const MediaPerson(id: 'p1', name: 'Actor', type: 'Actor'),
        onOpen: (_) {},
      );
      await tester.pump();
      expect(pushed.last, isA<PeekPageRoute<void>>());

      AppRoutes.openDedupe(ctx, account: account);
      await tester.pump();
      expect(pushed.last, isA<PeekPageRoute<void>>());
    });

    testWidgets(
      'Scheme C: PersonWorksPage.avatarRectFor matches layout and glides avatar from PeekTapAnchor',
      (tester) async {
        AppMotion.debugOverrideIsTest = false;
        addTearDown(() => AppMotion.debugOverrideIsTest = null);

        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final account = AuthenticatedServer(
          server: DiscoveredServer(
            kind: ServerKind.jellyfin,
            name: 'Test',
            version: '10.10.0',
            serverId: 'srv-1',
            apiBaseUri: Uri.parse('http://127.0.0.1:8096'),
          ),
          userId: 'u1',
          userName: 'tester',
          deviceId: 'd1',
          accessToken: 'tok',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mediaLibraryProvider.overrideWithValue(_StubPersonService()),
              actorFavoritesStoreProvider.overrideWithValue(
                MemoryActorFavoritesStore(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Align(
                    alignment: const Alignment(-0.5, 0.4),
                    child: PeekTapAnchor(
                      cornerRadius: 18.0,
                      child: InkWell(
                        key: const ValueKey('person-tap-tile'),
                        onTap: () => AppRoutes.openPersonWorks(
                          context,
                          account: account,
                          person: const MediaPerson(
                            id: 'actor-1',
                            name: 'Actor Name',
                            type: 'Actor',
                          ),
                          onOpen: (_) {},
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            PeekTapAnchorTarget(
                              child: SizedBox.square(
                                key: ValueKey('source-avatar-box'),
                                dimension: 52,
                                child: ColoredBox(color: Colors.amber),
                              ),
                            ),
                            SizedBox(height: 8),
                            Text('Actor Name'),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final sourceRect = tester.getRect(
          find.byKey(const ValueKey('source-avatar-box')),
        );
        final expectedDestRect = PersonWorksPage.avatarRectFor(
          const Size(1280, 800),
          EdgeInsets.zero,
        );

        // Tap the label below the avatar: PeekTapAnchor must still record the
        // inner avatar box rect rather than the whole tile.
        await tester.tap(find.text('Actor Name'));
        await tester.pump();
        expect(PeekMotionOrigin.lastTapRect, sourceRect);
        expect(PeekMotionOrigin.lastTapCornerRadius, 18.0);

        await tester.pump(const Duration(milliseconds: 90));
        final flyerFinder = find.byKey(const ValueKey('peek-avatar-flyer'));
        expect(flyerFinder, findsOneWidget);
        final midRect = tester.getRect(flyerFinder);
        expect(
          (midRect.center - expectedDestRect.center).distance,
          lessThan((sourceRect.center - expectedDestRect.center).distance),
        );
        final slotDuringFlight = tester.widget<Opacity>(
          find.byKey(const ValueKey('person-header-avatar-slot')),
        );
        expect(slotDuringFlight.opacity, 0.0);

        await tester.pumpAndSettle();
        expect(flyerFinder, findsNothing);
        expect(PeekSharedFlight.activeCardToken.value, isNull);
        final settledSlot = tester.widget<Opacity>(
          find.byKey(const ValueKey('person-header-avatar-slot')),
        );
        expect(settledSlot.opacity, 1.0);

        final renderedHeaderAvatar = tester.getRect(
          find.byKey(const ValueKey('person-header-avatar-slot')),
        );
        expect(
          (renderedHeaderAvatar.left - expectedDestRect.left).abs(),
          lessThan(0.5),
        );
        expect(
          (renderedHeaderAvatar.top - expectedDestRect.top).abs(),
          lessThan(0.5),
        );
        expect(
          renderedHeaderAvatar.width,
          closeTo(PersonWorksPage.avatarDimension, 0.5),
        );
        expect(
          renderedHeaderAvatar.height,
          closeTo(PersonWorksPage.avatarDimension, 0.5),
        );
        final topBarRect = tester.getRect(find.byType(PeekSubpageTopBar));
        expect(topBarRect.top, 0.0);
        expect(topBarRect.left, 0.0);
        expect(topBarRect.height, AppChrome.windowControlsHeight);

        // Pop without scrolling: avatar flies smoothly back to originRect.
        final nav = tester.state<NavigatorState>(find.byType(Navigator));
        nav.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(flyerFinder, findsOneWidget);
        final returnMidRect = tester.getRect(flyerFinder);
        expect(
          (returnMidRect.center - sourceRect.center).distance,
          lessThan((expectedDestRect.center - sourceRect.center).distance),
        );

        await tester.pumpAndSettle();
        expect(find.text('Actor Name'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PersonWorksPage Scheme A Enhanced filters by kind, unplayed, and sorts cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final account = AuthenticatedServer(
          server: DiscoveredServer(
            kind: ServerKind.jellyfin,
            name: 'Home',
            version: '10.11.6',
            serverId: 'srv-2',
            apiBaseUri: Uri.parse('http://127.0.0.1:8096'),
          ),
          userId: 'u1',
          userName: 'tester',
          deviceId: 'dev1',
          accessToken: 'tok1',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mediaLibraryProvider.overrideWithValue(_MixedWorksStubService()),
              actorFavoritesStoreProvider.overrideWithValue(
                MemoryActorFavoritesStore(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: PersonWorksPage(
                account: account,
                person: const MediaPerson(
                  id: 'p2',
                  name: 'Test Director',
                  type: 'Director',
                ),
                onOpen: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Movie Played'), findsOneWidget);
        expect(find.text('Series Unplayed'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('person-works-kind-series')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Movie Played'), findsNothing);
        expect(find.text('Series Unplayed'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('person-works-kind-all')));
        await tester.pumpAndSettle();
        expect(find.text('Movie Played'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('person-works-unplayed-filter')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Movie Played'), findsNothing);
        expect(find.text('Movie Unplayed'), findsOneWidget);
        expect(find.text('Series Unplayed'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PeekSubpageTopBar fires onBack once on left edge tap and once on icon center tap',
      (tester) async {
        var backCount = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: Stack(
                children: [
                  PeekSubpageTopBar(
                    title: 'Top Bar Test',
                    backButtonKey: const ValueKey('top-bar-back'),
                    onBack: () => backCount++,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap inside the 8 px left margin dead-zone that used to miss IconButton.
        await tester.tapAt(const Offset(4, 27));
        await tester.pump();
        expect(backCount, 1);

        // Tap directly on the center of the IconButton — must not double-fire.
        await tester.tap(find.byKey(const ValueKey('top-bar-back')));
        await tester.pump();
        expect(backCount, 2);
      },
    );
  });
}

class _MixedWorksStubService extends MediaLibraryService {
  _MixedWorksStubService() : super(Dio());

  @override
  Future<MediaPage> getItemsForPerson(
    AuthenticatedServer account, {
    required String personId,
    int startIndex = 0,
    int limit = 40,
    bool forceRefresh = false,
  }) async {
    return const MediaPage(
      items: [
        MediaItem(
          id: 'm1',
          name: 'Movie Played',
          kind: MediaItemKind.movie,
          productionYear: 2023,
          played: true,
        ),
        MediaItem(
          id: 'm2',
          name: 'Movie Unplayed',
          kind: MediaItemKind.movie,
          productionYear: 2024,
          played: false,
        ),
        MediaItem(
          id: 's1',
          name: 'Series Unplayed',
          kind: MediaItemKind.series,
          productionYear: 2022,
          played: false,
        ),
      ],
      totalRecordCount: 3,
      nextStartIndex: 3,
    );
  }
}

class _StubPersonService extends MediaLibraryService {
  _StubPersonService() : super(Dio());

  @override
  Future<MediaPage> getItemsForPerson(
    AuthenticatedServer account, {
    required String personId,
    int startIndex = 0,
    int limit = 40,
    bool forceRefresh = false,
  }) async {
    return MediaPage(
      items: List.generate(
        6,
        (i) =>
            MediaItem(id: 'w-$i', name: 'Work $i', kind: MediaItemKind.movie),
      ),
      totalRecordCount: 6,
      nextStartIndex: 6,
    );
  }
}

class _RecordingObserver extends NavigatorObserver {
  _RecordingObserver(this.pushed);
  final List<Route<dynamic>> pushed;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route);
  }
}
