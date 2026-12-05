import 'dart:async';

import 'package:dio/dio.dart';
import 'package:embyplayer/src/app/glass.dart';
import 'package:embyplayer/src/app/theme.dart';
import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/features/details/presentation/detail_hero_layout.dart';
import 'package:embyplayer/src/features/details/presentation/media_detail_page.dart';
import 'package:embyplayer/src/features/servers/data/media_library_service.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final account = AuthenticatedServer(
    server: DiscoveredServer(
      kind: ServerKind.jellyfin,
      name: 'Living Room',
      version: '10.11.6',
      serverId: 'server-id',
      apiBaseUri: Uri.parse('http://192.168.1.20:8096'),
    ),
    userId: 'user-id',
    userName: 'Alex',
    deviceId: 'device-id',
    accessToken: 'secret-token',
  );
  const item = MediaItem(
    id: 'movie-id',
    name: '示例电影',
    kind: MediaItemKind.movie,
  );

  for (final size in const [Size(375, 812), Size(1280, 800)]) {
    testWidgets('lays out media details at ${size.width.toInt()} pixels', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mediaLibraryProvider.overrideWithValue(_FakeDetailService()),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: MediaDetailPage(account: account, initialItem: item),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('示例电影'), findsWidgets);
      expect(find.text('立即播放'), findsOneWidget);
      expect(find.text('剧情简介'), findsOneWidget);
      expect(find.text('演员阵容'), findsOneWidget);
      expect(find.text('示例演员'), findsOneWidget);
      expect(find.text('相似推荐'), findsOneWidget);
      expect(find.text('推荐电影'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  // The card-to-poster flight computes its destination from the window size
  // before the page is laid out. If the hero ever reserves a different
  // rectangle, the poster jumps at hand-off — so measure the real one.
  for (final size in const [
    Size(1280, 800),
    Size(1024, 700),
    Size(900, 760),
    Size(720, 900),
  ]) {
    testWidgets('reserves the flight destination at ${size.width.toInt()}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mediaLibraryProvider.overrideWithValue(_FakeDetailService()),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: MediaDetailPage(account: account, initialItem: item),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final actual = tester.getRect(find.byType(DetailPosterArt));
      final expected = DetailHeroLayout.of(size).posterRect;
      expect(actual.left, closeTo(expected.left, 0.5));
      expect(actual.top, closeTo(expected.top, 0.5));
      expect(actual.width, closeTo(expected.width, 0.5));
      expect(actual.height, closeTo(expected.height, 0.5));
      expect(
        actual.width / actual.height,
        closeTo(DetailHeroLayout.posterAspectRatio, 0.001),
      );
    });
  }

  testWidgets('toggles favorite and watched state from details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _FakeDetailService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [mediaLibraryProvider.overrideWithValue(service)],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: MediaDetailPage(account: account, initialItem: item),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('detail-favorite-button')));
    await tester.pumpAndSettle();
    expect(service.favoriteValue, isTrue);
    expect(find.widgetWithText(OutlinedButton, '已收藏'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('detail-played-button')));
    await tester.pumpAndSettle();
    expect(service.playedValue, isTrue);
    expect(find.widgetWithText(OutlinedButton, '已观看'), findsOneWidget);
  });

  testWidgets('opens the selected actor filmography from the cast card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _FakeDetailService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [mediaLibraryProvider.overrideWithValue(service)],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: MediaDetailPage(account: account, initialItem: item),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final actorCard = find.byKey(const ValueKey('person-card-person-id'));
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -720),
    );
    await tester.pumpAndSettle();
    await tester.tap(actorCard);
    await tester.pumpAndSettle();

    expect(service.requestedPersonIds, ['person-id']);
    expect(find.byKey(const ValueKey('person-work-credit-id')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('displays seasons and episodes for TV series', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _FakeDetailService();
    const seriesItem = MediaItem(
      id: 'series-id',
      name: '示例剧集',
      kind: MediaItemKind.series,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [mediaLibraryProvider.overrideWithValue(service)],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: MediaDetailPage(account: account, initialItem: seriesItem),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('剧集选集'), findsOneWidget);
    expect(find.text('第一集 序章'), findsOneWidget);
    expect(find.text('第 1 季'), findsOneWidget);
    expect(find.text('第 2 季'), findsOneWidget);
  });

  testWidgets(
    'displays collection badge and section when item belongs to a collection',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _FakeDetailService()
        ..collections = const [
          MediaItem(
            id: 'boxset-matrix',
            name: '黑客帝国（系列）',
            kind: MediaItemKind.folder,
          ),
        ]
        ..collectionItems = const [
          MediaItem(
            id: 'movie-id',
            name: '示例电影',
            kind: MediaItemKind.movie,
            productionYear: 2026,
          ),
          MediaItem(
            id: 'movie-2',
            name: '黑客帝国 2',
            kind: MediaItemKind.movie,
            productionYear: 2003,
          ),
        ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaLibraryProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: MediaDetailPage(account: account, initialItem: item),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check collection badge in hero
      expect(find.text('所属合集 · 黑客帝国（系列）'), findsOneWidget);

      // Check collection section header and item
      expect(find.textContaining('黑客帝国（系列）'), findsWidgets);
      expect(find.text('黑客帝国 2'), findsOneWidget);
      expect(find.text('当前'), findsOneWidget);
    },
  );

  testWidgets(
    'renders and interacts with media tag chips and tag works dialog',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _FakeDetailService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaLibraryProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: MediaDetailPage(account: account, initialItem: item),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('detail-tag-赛博朋克')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('detail-tag-赛博朋克')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: find.byType(Dialog), matching: find.text('#赛博朋克')),
        findsOneWidget,
      );
      expect(find.text('银翼杀手 2049'), findsOneWidget);
    },
  );

  testWidgets(
    'uses unified stage backdrop without nested AmbientBackdrop or tight seam',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _FakeDetailService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaLibraryProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: MediaDetailPage(account: account, initialItem: item),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Option A removes the competing nested AmbientBackdrop.
      expect(find.byType(AmbientBackdrop), findsNothing);

      // The below-hero Bento section maintains >= 24px breathing space from
      // the hero sliver edge and renders dark smoked glass tint.
      final belowHeroPadding = tester.widget<Padding>(
        find
            .ancestor(
              of: find.text('剧情简介'),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Padding &&
                    w.padding == const EdgeInsets.fromLTRB(24, 24, 24, 64),
              ),
            )
            .first,
      );
      expect(
        belowHeroPadding.padding,
        const EdgeInsets.fromLTRB(24, 24, 24, 64),
      );

      // Scrolling down smoothly shifts the unified stage backdrop upward.
      final stagePositionedFinder = find.descendant(
        of: find.byType(IgnorePointer),
        matching: find.byWidgetPredicate(
          (w) => w is Positioned && w.height != null && w.height! >= 820.0,
        ),
      );
      expect(stagePositionedFinder, findsOneWidget);
      expect(tester.widget<Positioned>(stagePositionedFinder).top, 0.0);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -240));
      await tester.pump();
      expect(
        tester.widget<Positioned>(stagePositionedFinder).top,
        lessThan(0.0),
      );
    },
  );

  testWidgets(
    'preserves anchor-morph shrink-back return animation after scrolling MediaDetailPage',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _FakeDetailService();
      const origin = Rect.fromLTWH(860, 420, 160, 240);
      final navigatorKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaLibraryProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.dark(),
            navigatorKey: navigatorKey,
            home: const Scaffold(body: SizedBox.expand()),
          ),
        ),
      );
      await tester.pump();

      unawaited(
        navigatorKey.currentState!.push(
          PeekSpatialPageRoute<void>(
            forceTransitionInTest: true,
            originRect: origin,
            destination: (size) => DetailHeroLayout.of(size).posterRect,
            sharedPoster: const ColoredBox(color: Color(0xFF3366AA)),
            transitionDuration: const Duration(milliseconds: 440),
            reverseTransitionDuration: const Duration(milliseconds: 340),
            builder: (_) =>
                MediaDetailPage(account: account, initialItem: item),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll far past the hero poster (680px > poster bottom 616px).
      final scrollView = find.byType(CustomScrollView);
      final scrollable = tester
          .widget<CustomScrollView>(scrollView)
          .controller!;
      scrollable.jumpTo(680);
      await tester.pump();
      expect(scrollable.offset, greaterThanOrEqualTo(600));

      // Pop back and advance mid-way into the 340ms reverse animation.
      navigatorKey.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 170));

      expect(find.byKey(const ValueKey('anchor-border')), findsOneWidget);
      expect(find.byKey(const ValueKey('anchor-shadow')), findsOneWidget);
      expect(find.byKey(const Key('scrolled-cover-box')), findsOneWidget);

      final clipFinder = find.ancestor(
        of: find.byKey(const Key('scrolled-cover-box')),
        matching: find.byType(ClipRRect),
      );
      final clipWidget = tester.widget<ClipRRect>(clipFinder.first);
      final clipBox = tester.renderObject<RenderBox>(clipFinder.first);
      final clipRect = clipWidget.clipper!.getClip(clipBox.size);
      expect(clipRect.width, lessThan(1280));
      expect(clipRect.width, greaterThan(origin.width));

      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'keeps primary item details visible when similar recommendations fail',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mediaLibraryProvider.overrideWithValue(
              _FakeDetailService(
                similarError: const MediaLibraryException('媒体服务器响应超时，请稍后重试。'),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: MediaDetailPage(account: account, initialItem: item),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('示例电影'), findsWidgets);
      expect(find.text('剧情简介'), findsOneWidget);
      expect(find.text('相似推荐暂时无法读取：媒体服务器响应超时，请稍后重试。'), findsOneWidget);
      expect(find.text('重新读取'), findsNothing);
    },
  );

  testWidgets(
    'renders primary details, cast, and collection items and allows scrolling/tapping while getSimilar is pending',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final similarCompleter = Completer<List<MediaItem>>();
      final service = _FakeDetailService(similarCompleter: similarCompleter)
        ..collections = const [
          MediaItem(
            id: 'boxset-matrix',
            name: '黑客帝国（系列）',
            kind: MediaItemKind.folder,
          ),
        ]
        ..collectionItems = const [
          MediaItem(
            id: 'movie-id',
            name: '示例电影',
            kind: MediaItemKind.movie,
            productionYear: 2026,
          ),
          MediaItem(
            id: 'movie-2',
            name: '黑客帝国 2',
            kind: MediaItemKind.movie,
            productionYear: 2003,
          ),
        ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaLibraryProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: MediaDetailPage(account: account, initialItem: item),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      // Primary details, cast, and collection items are already rendered while getSimilar is pending.
      expect(find.text('示例电影'), findsWidgets);
      expect(find.text('一段用于验证详情页布局的电影简介。'), findsWidgets);
      expect(find.text('所属合集 · 黑客帝国（系列）'), findsOneWidget);
      expect(find.text('黑客帝国 2'), findsOneWidget);
      expect(find.text('示例演员'), findsOneWidget);
      expect(find.text('相似推荐'), findsNothing);

      // Mouse wheel scroll works immediately because below-hero sections already populate scroll extent.
      final scrollView = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView).first,
      );
      final controller = scrollView.controller!;
      expect(controller.position.maxScrollExtent, greaterThan(0));

      await tester.sendEventToBinding(
        const PointerScrollEvent(
          position: Offset(640, 400),
          scrollDelta: Offset(0, 240),
        ),
      );
      await tester.pump(const Duration(milliseconds: 220));
      expect(controller.offset, greaterThan(0));

      // Scroll back up cleanly and tap interactive controls while getSimilar is still in flight.
      controller.jumpTo(0);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('detail-favorite-button')));
      await tester.pump();
      expect(service.favoriteValue, isTrue);

      similarCompleter.complete(const [
        MediaItem(
          id: 'similar-id',
          name: '推荐电影',
          kind: MediaItemKind.movie,
          productionYear: 2025,
        ),
      ]);
      await tester.pumpAndSettle();

      expect(find.text('相似推荐'), findsOneWidget);
      expect(find.text('推荐电影'), findsOneWidget);
    },
  );

  testWidgets(
    'preserves user favorite toggle made before slow getItem completes',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final itemCompleter = Completer<MediaItem>();
      final service = _FakeDetailService(itemCompleter: itemCompleter);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaLibraryProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: MediaDetailPage(account: account, initialItem: item),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('detail-favorite-button')));
      await tester.pump();
      expect(service.favoriteValue, isTrue);
      expect(find.widgetWithText(OutlinedButton, '已收藏'), findsOneWidget);

      itemCompleter.complete(
        const MediaItem(
          id: 'movie-id',
          name: '示例电影',
          kind: MediaItemKind.movie,
          overview: '慢速返回但保留用户本地切换。',
          favorite: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('慢速返回但保留用户本地切换。'), findsWidgets);
      expect(find.widgetWithText(OutlinedButton, '已收藏'), findsOneWidget);
    },
  );

  testWidgets(
    'starts fetching during route transition without rebuilding mid-flight, then commits on settle',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final previousIsTest = AppMotion.debugOverrideIsTest;
      AppMotion.debugOverrideIsTest = false;
      addTearDown(() => AppMotion.debugOverrideIsTest = previousIsTest);

      final itemCompleter = Completer<MediaItem>();
      final similarCompleter = Completer<List<MediaItem>>();
      final service = _FakeDetailService(
        itemCompleter: itemCompleter,
        similarCompleter: similarCompleter,
      );
      final navigatorKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaLibraryProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.dark(),
            navigatorKey: navigatorKey,
            home: const Scaffold(body: SizedBox.expand()),
          ),
        ),
      );
      await tester.pump();

      unawaited(
        navigatorKey.currentState!.push(
          PeekSpatialPageRoute<void>(
            forceTransitionInTest: true,
            originRect: const Rect.fromLTWH(140, 220, 160, 240),
            destination: (size) => DetailHeroLayout.of(size).posterRect,
            sharedPoster: const ColoredBox(color: Color(0xFF3366AA)),
            transitionDuration: const Duration(milliseconds: 440),
            reverseTransitionDuration: const Duration(milliseconds: 340),
            builder: (_) =>
                MediaDetailPage(account: account, initialItem: item),
          ),
        ),
      );
      await tester.pump();

      // Network request started immediately on push instead of waiting 440ms.
      expect(service.getItemCalls, 1);

      // Even if getItem returns mid-flight, UI waits for transition settle so it causes 0 mid-flight rebuilds.
      itemCompleter.complete(
        const MediaItem(
          id: 'movie-id',
          name: '示例电影',
          kind: MediaItemKind.movie,
          overview: '早拉取晚落位简介。',
          people: [MediaPerson(id: 'person-id', name: '示例演员', type: 'Actor')],
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('早拉取晚落位简介。'), findsNothing);

      // Once route animation completes and one post-frame runs, details appear immediately even with slow similar.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text('早拉取晚落位简介。'), findsWidgets);
      expect(find.text('示例演员'), findsOneWidget);

      similarCompleter.complete(const []);
      await tester.pump();
    },
  );
}

class _FakeDetailService extends MediaLibraryService {
  _FakeDetailService({
    this.similarError,
    this.itemCompleter,
    this.similarCompleter,
  }) : super(Dio());

  bool? favoriteValue;
  bool? playedValue;
  int getItemCalls = 0;
  final requestedPersonIds = <String>[];
  List<MediaItem> collections = const [];
  List<MediaItem> collectionItems = const [];
  final MediaLibraryException? similarError;
  final Completer<MediaItem>? itemCompleter;
  final Completer<List<MediaItem>>? similarCompleter;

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
    return MediaPage(
      items: [
        MediaItem(
          id: 'tagged-movie-1',
          name: '银翼杀手 2049',
          kind: MediaItemKind.movie,
          tags: [tag ?? '赛博朋克'],
        ),
      ],
      totalRecordCount: 1,
      nextStartIndex: 1,
    );
  }

  @override
  Future<List<MediaItem>> getCollectionsForItem(
    AuthenticatedServer account,
    String itemId, {
    bool forceRefresh = false,
  }) async {
    return collections;
  }

  @override
  Future<List<MediaItem>> getCollectionItems(
    AuthenticatedServer account,
    String collectionId, {
    int limit = 50,
    bool forceRefresh = false,
  }) async {
    return collectionItems;
  }

  @override
  Future<MediaItem> getItem(
    AuthenticatedServer account,
    String itemId, {
    bool forceRefresh = false,
  }) async {
    getItemCalls++;
    if (itemCompleter != null) {
      return itemCompleter!.future;
    }
    if (itemId == 'series-id') {
      return const MediaItem(
        id: 'series-id',
        name: '示例剧集',
        kind: MediaItemKind.series,
        overview: '剧集简介。',
      );
    }
    return const MediaItem(
      id: 'movie-id',
      name: '示例电影',
      kind: MediaItemKind.movie,
      overview: '一段用于验证详情页布局的电影简介。',
      productionYear: 2026,
      runTime: Duration(minutes: 108),
      genres: ['剧情', '科幻'],
      tags: ['赛博朋克', '反乌托邦'],
      communityRating: 8.4,
      officialRating: 'PG-13',
      people: [
        MediaPerson(id: 'person-id', name: '示例演员', type: 'Actor', role: '主角'),
      ],
    );
  }

  @override
  Future<List<MediaItem>> getEpisodesForSeries(
    AuthenticatedServer account, {
    required String seriesId,
    bool forceRefresh = false,
  }) async {
    return const [
      MediaItem(
        id: 'ep-1',
        name: '第一集 序章',
        kind: MediaItemKind.episode,
        indexNumber: 1,
        parentIndexNumber: 1,
        runTime: Duration(minutes: 45),
      ),
      MediaItem(
        id: 'ep-2',
        name: '第二集 启程',
        kind: MediaItemKind.episode,
        indexNumber: 2,
        parentIndexNumber: 1,
        runTime: Duration(minutes: 48),
      ),
      MediaItem(
        id: 'ep-3',
        name: '第二季 第一集',
        kind: MediaItemKind.episode,
        indexNumber: 1,
        parentIndexNumber: 2,
        runTime: Duration(minutes: 50),
      ),
    ];
  }

  @override
  Future<List<MediaItem>> getSimilar(
    AuthenticatedServer account,
    String itemId, {
    int limit = 12,
    bool forceRefresh = false,
  }) async {
    if (similarCompleter != null) {
      return similarCompleter!.future;
    }
    if (similarError != null) {
      throw similarError!;
    }
    return const [
      MediaItem(
        id: 'similar-id',
        name: '推荐电影',
        kind: MediaItemKind.movie,
        productionYear: 2025,
      ),
    ];
  }

  @override
  Future<MediaPage> getItemsForPerson(
    AuthenticatedServer account, {
    required String personId,
    int startIndex = 0,
    int limit = 40,
    bool forceRefresh = false,
  }) async {
    requestedPersonIds.add(personId);
    return const MediaPage(
      items: [
        MediaItem(
          id: 'credit-id',
          name: '演员作品',
          kind: MediaItemKind.movie,
          productionYear: 2026,
        ),
      ],
      totalRecordCount: 1,
      nextStartIndex: 1,
    );
  }

  @override
  Future<void> setFavorite(
    AuthenticatedServer account,
    String itemId, {
    required bool favorite,
  }) async {
    favoriteValue = favorite;
  }

  @override
  Future<void> setPlayed(
    AuthenticatedServer account,
    String itemId, {
    required bool played,
  }) async {
    playedValue = played;
  }
}
