import 'package:dio/dio.dart';
import 'package:embyplayer/src/app/glass.dart';
import 'package:embyplayer/src/app/theme.dart';
import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/features/library/presentation/media_library_controls.dart';
import 'package:embyplayer/src/features/library/presentation/media_library_page.dart';
import 'package:embyplayer/src/features/local_library/data/local_media_library_service.dart';
import 'package:embyplayer/src/features/local_library/data/local_media_library_store.dart';
import 'package:embyplayer/src/core/domain/local_media_library.dart';
import 'package:embyplayer/src/features/servers/data/media_library_service.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/server.dart';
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

  for (final size in const [Size(375, 812), Size(768, 900), Size(1280, 800)]) {
    testWidgets('lays out media library at ${size.width.toInt()} pixels', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mediaLibraryProvider.overrideWithValue(_FakeLibraryService()),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: MediaLibraryPage(account: account, onGoHome: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Living Room 媒体库'), findsOneWidget);
      expect(find.text('电影 1'), findsOneWidget);
      final librarySelector = find.byKey(const ValueKey('library-selector'));
      expect(librarySelector, findsOneWidget);
      await tester.drag(librarySelector, const Offset(-2000, 0));
      await tester.pumpAndSettle();
      expect(find.text('媒体库 8'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('loads the next page when scrolling near the end', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _FakeLibraryService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [mediaLibraryProvider.overrideWithValue(service)],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: MediaLibraryPage(account: account, onGoHome: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(service.requestedStartIndexes, [0]);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -10000));
    await tester.pumpAndSettle();

    expect(service.requestedStartIndexes, contains(60));
    expect(find.text('电影 61'), findsOneWidget);
  });

  testWidgets('browses a local library without a server account', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localMediaLibraryProvider.overrideWithValue(
            _FakeLocalLibraryService(),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: MediaLibraryPage(
              account: null,
              localLibraries: [
                LocalMediaLibrary(
                  id: 'local-library',
                  name: '本地电影',
                  path: r'C:\Media',
                  addedAt: DateTime(2026, 8, 4),
                ),
              ],
              onGoHome: _noop,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('你的本地放映架'), findsOneWidget);
    expect(find.text('Local Movie 2026'), findsOneWidget);
    expect(find.byKey(const ValueKey('library-select-button')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('applies sorting, filters, year and grid density', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _FakeLibraryService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [mediaLibraryProvider.overrideWithValue(service)],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: MediaLibraryPage(account: account, onGoHome: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final initialGrid = tester.widget<SliverGrid>(find.byType(SliverGrid));
    final initialColumns =
        (initialGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
            .crossAxisCount;
    await tester.tap(find.byTooltip('紧凑视图'));
    await tester.pump();
    final compactGrid = tester.widget<SliverGrid>(find.byType(SliverGrid));
    expect(
      (compactGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount,
      initialColumns + 1,
    );

    await tester.tap(find.byKey(const ValueKey('library-sort-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('评分最高').last);
    await tester.pumpAndSettle();
    expect(service.requestedSorts.last, MediaLibrarySort.ratingDescending);

    await tester.tap(find.byKey(const ValueKey('library-filter-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, '电影'));
    await tester.tap(find.widgetWithText(FilterChip, '已收藏'));
    await tester.enterText(
      find.byKey(const ValueKey('library-year-filter')),
      '2025',
    );
    await tester.tap(find.text('应用筛选'));
    await tester.pumpAndSettle();

    expect(service.requestedKinds.last, MediaLibraryKindFilter.movies);
    expect(service.requestedStatuses.last, MediaLibraryStatusFilter.favorites);
    expect(service.requestedYears.last, 2025);
    expect(find.text('筛选 · 3'), findsOneWidget);
  });

  testWidgets('supports favorite and played bulk actions', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _FakeLibraryService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [mediaLibraryProvider.overrideWithValue(service)],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: MediaLibraryPage(account: account, onGoHome: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('library-select-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-card-artwork-item-0')));
    await tester.pumpAndSettle();
    expect(find.text('已选择 1 项'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bulk-favorite-button')));
    await tester.pumpAndSettle();

    expect(service.favoriteIds, {'item-0'});
    expect(service.favoriteValue, isTrue);
    expect(find.text('已收藏 1 项'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('library-select-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('media-card-artwork-item-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bulk-played-button')));
    await tester.pumpAndSettle();

    expect(service.playedIds, {'item-1'});
    expect(service.playedValue, isTrue);
  });

  testWidgets('opens nested series content and shows a breadcrumb', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _FakeLibraryService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [mediaLibraryProvider.overrideWithValue(service)],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: MediaLibraryPage(account: account, onGoHome: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final seriesTitle = find.text('示例剧集');
    expect(seriesTitle, findsOneWidget);
    final titleCenter = tester.getCenter(seriesTitle);
    await tester.tapAt(Offset(titleCenter.dx, titleCenter.dy - 100));
    await tester.pumpAndSettle();

    expect(service.requestedParentIds.last, 'series-id');
    expect(find.text('第 1 季'), findsOneWidget);
    expect(find.text('媒体库 1'), findsWidgets);
  });

  testWidgets('supports bulk selection and batch delete', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fakeService = _FakeLibraryService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mediaLibraryProvider.overrideWithValue(fakeService)],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: MediaLibraryPage(account: account, onGoHome: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Enter selection mode via toolbar
    final selectButton = find.byKey(const ValueKey('library-select-button'));
    expect(selectButton, findsOneWidget);
    await tester.tap(selectButton);
    await tester.pumpAndSettle();

    // Select item-0
    await tester.tap(find.byKey(const ValueKey('media-card-artwork-item-0')));
    await tester.pumpAndSettle();

    // Tap bulk delete button
    final bulkDeleteButton = find.byKey(const ValueKey('bulk-delete-button'));
    expect(bulkDeleteButton, findsOneWidget);
    await tester.tap(bulkDeleteButton);
    await tester.pumpAndSettle();

    // Confirm delete dialog
    expect(find.text('确认删除'), findsOneWidget);
    await tester.tap(find.text('确认删除'));
    await tester.pumpAndSettle();

    expect(fakeService.deletedIds, isNotEmpty);
  });

  testWidgets(
    'preserves scroll offset and items when returning from media detail',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _FakeLibraryService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaLibraryProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: MediaLibraryPage(account: account, onGoHome: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll down
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();

      final scrollable = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      final controller = scrollable.controller!;
      final offsetBeforeOpen = controller.offset;
      expect(offsetBeforeOpen, greaterThan(100));

      // Tap on a visible media card to open detail page
      final card = find.byKey(const ValueKey('media-card-artwork-item-5'));
      expect(card, findsOneWidget);
      await tester.tap(card);
      await tester.pumpAndSettle();

      // In detail page, tap back
      expect(find.byTooltip('返回'), findsOneWidget);
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();

      // Back in media library, verify scroll position was preserved
      expect(find.byType(MediaLibraryPage), findsOneWidget);
      expect(controller.offset, closeTo(offsetBeforeOpen, 2.0));
      expect(
        find.byKey(const ValueKey('media-card-artwork-item-5')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'MediaLibraryPage supports filtering by initialTag and tag filter dialog',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _FakeLibraryService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaLibraryProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: MediaLibraryPage(
                account: account,
                initialTag: '科幻',
                onGoHome: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(service.requestedTags, contains('科幻'));
    },
  );

  testWidgets(
    'falls back to remote library and keeps selector visible when local library is inaccessible',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final localService = _FakeLocalLibraryService(throwOnGetItems: true);
      final remoteService = _FakeLibraryService();
      final localLibrary = LocalMediaLibrary(
        id: 'local-library',
        name: '已存',
        path: r'H:\7777\已存',
        addedAt: DateTime(2026, 10, 24),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localMediaLibraryProvider.overrideWithValue(localService),
            mediaLibraryProvider.overrideWithValue(remoteService),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: MediaLibraryPage(
                account: account,
                localLibraries: [localLibrary],
                onGoHome: _noop,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('媒体库读取失败'), findsNothing);
      expect(
        find.text('本地媒体库「已存」本地文件夹已被移动、删除或当前不可访问，已自动切换至「媒体库 1」。'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('library-selector')), findsOneWidget);
      expect(find.text('已存'), findsOneWidget);
      expect(find.text('媒体库 1'), findsWidgets);
      expect(find.text('电影 1'), findsOneWidget);
      expect(remoteService.requestedParentIds, ['library-0']);
    },
  );

  testWidgets(
    'switches to remote library when account finishes restoring after local failure',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final localService = _FakeLocalLibraryService(throwOnGetItems: true);
      final remoteService = _FakeLibraryService();
      final localLibrary = LocalMediaLibrary(
        id: 'local-library',
        name: '已存',
        path: r'H:\7777\已存',
        addedAt: DateTime(2026, 10, 24),
      );

      Widget buildApp(AuthenticatedServer? currentAccount) => ProviderScope(
        overrides: [
          localMediaLibraryProvider.overrideWithValue(localService),
          mediaLibraryProvider.overrideWithValue(remoteService),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: MediaLibraryPage(
              account: currentAccount,
              localLibraries: [localLibrary],
              onGoHome: _noop,
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildApp(null));
      await tester.pumpAndSettle();
      expect(find.text('本地文件夹已被移动、删除或当前不可访问。'), findsOneWidget);
      expect(find.byKey(const ValueKey('library-selector')), findsOneWidget);

      await tester.pumpWidget(buildApp(account));
      await tester.pumpAndSettle();

      expect(find.text('媒体库读取失败'), findsNothing);
      expect(find.text('电影 1'), findsOneWidget);
      expect(remoteService.requestedParentIds, contains('library-0'));
    },
  );

  testWidgets(
    'keeps library selector visible when selected remote library item query fails',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final remoteService = _FakeLibraryService(
        failingParentIds: {'library-0'},
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaLibraryProvider.overrideWithValue(remoteService)],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: MediaLibraryPage(account: account, onGoHome: _noop),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('媒体库读取失败'), findsNothing);
      expect(find.byKey(const ValueKey('library-selector')), findsOneWidget);
      expect(find.text('暂时无法读取「library-0」'), findsOneWidget);

      await tester.tap(find.text('媒体库 2').first);
      await tester.pumpAndSettle();

      expect(find.text('电影 1'), findsOneWidget);
      expect(remoteService.requestedParentIds.last, 'library-1');
    },
  );

  testWidgets(
    'LibraryBulkActionBar uses Liquid Glass capsule and only enables BackdropFilter while active',
    (tester) async {
      Widget buildBar({required bool active}) => MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Center(
            child: LibraryBulkActionBar(
              selectedCount: 2,
              allLoadedSelected: false,
              busyLabel: null,
              favoriteTarget: true,
              playedTarget: true,
              showUserStates: true,
              active: active,
              onSelectAll: _noop,
              onFavorite: _noop,
              onPlayed: _noop,
              onDelete: _noop,
              onPlayQueue: _noop,
              onClose: _noop,
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildBar(active: false));
      expect(find.byType(VisionGlassCapsuleIsland), findsOneWidget);
      expect(find.byType(LiquidGlassRim), findsWidgets);
      expect(find.byType(BackdropFilter), findsNothing);

      await tester.pumpWidget(buildBar(active: true));
      expect(find.byType(VisionGlassCapsuleIsland), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
    },
  );
}

void _noop() {}

class _FakeLocalLibraryService extends LocalMediaLibraryService {
  _FakeLocalLibraryService({this.throwOnGetItems = false})
    : super(MemoryLocalMediaLibraryStore());

  final bool throwOnGetItems;

  @override
  MediaItem libraryItem(LocalMediaLibrary library) {
    return MediaItem(
      id: 'local-library:${library.id}',
      name: library.name,
      kind: MediaItemKind.folder,
      collectionType: 'local',
      source: MediaItemSource.local,
      sourcePath: library.path,
    );
  }

  @override
  Future<MediaPage> getItems(
    MediaItem parent, {
    int startIndex = 0,
    int limit = 60,
    MediaLibrarySort sort = MediaLibrarySort.nameAscending,
    MediaLibraryKindFilter kind = MediaLibraryKindFilter.all,
    MediaLibraryStatusFilter status = MediaLibraryStatusFilter.all,
    MediaResolutionFilter resolution = MediaResolutionFilter.all,
    double? minCommunityRating,
    int? productionYear,
  }) async {
    if (throwOnGetItems) {
      throw const LocalMediaLibraryException('本地文件夹已被移动、删除或当前不可访问。');
    }
    return const MediaPage(
      items: [
        MediaItem(
          id: 'local-item',
          name: 'Local Movie 2026',
          kind: MediaItemKind.video,
          source: MediaItemSource.local,
          sourcePath: r'C:\Media\Local.Movie.2026.mkv',
        ),
      ],
      totalRecordCount: 1,
      nextStartIndex: 1,
    );
  }
}

class _FakeLibraryService extends MediaLibraryService {
  _FakeLibraryService({this.failingParentIds = const {}}) : super(Dio());

  final Set<String> failingParentIds;

  final requestedStartIndexes = <int>[];
  final requestedParentIds = <String>[];
  final requestedSorts = <MediaLibrarySort>[];
  final requestedKinds = <MediaLibraryKindFilter>[];
  final requestedStatuses = <MediaLibraryStatusFilter>[];
  final requestedYears = <int?>[];
  final requestedTags = <String?>[];
  Set<String> favoriteIds = {};
  bool? favoriteValue;
  Set<String> playedIds = {};
  bool? playedValue;

  @override
  Future<List<MediaItem>> getLibraries(
    AuthenticatedServer account, {
    bool forceRefresh = false,
  }) async {
    return List.generate(
      8,
      (index) => MediaItem(
        id: 'library-$index',
        name: '媒体库 ${index + 1}',
        kind: MediaItemKind.folder,
      ),
    );
  }

  @override
  Future<List<String>> getTags(
    AuthenticatedServer account, {
    String? parentId,
    bool forceRefresh = false,
  }) async {
    return const ['4K', '科幻', '赛博朋克'];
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
    requestedStartIndexes.add(startIndex);
    if (parentId != null) requestedParentIds.add(parentId);
    requestedSorts.add(sort);
    requestedKinds.add(kind);
    requestedStatuses.add(status);
    requestedYears.add(productionYear);
    requestedTags.add(tag);
    if (parentId != null && failingParentIds.contains(parentId)) {
      throw MediaLibraryException('暂时无法读取「$parentId」');
    }
    final allItems = parentId == 'series-id'
        ? const [
            MediaItem(
              id: 'season-id',
              name: '第 1 季',
              kind: MediaItemKind.season,
            ),
          ]
        : [
            const MediaItem(
              id: 'series-id',
              name: '示例剧集',
              kind: MediaItemKind.series,
            ),
            ...List.generate(
              125,
              (index) => MediaItem(
                id: 'item-$index',
                name: '电影 ${index + 1}',
                kind: MediaItemKind.movie,
                productionYear: 2026,
                runTime: const Duration(minutes: 108),
              ),
            ),
          ];
    final end = (startIndex + limit).clamp(0, allItems.length);
    return MediaPage(
      items: startIndex >= allItems.length
          ? const []
          : allItems.sublist(startIndex, end),
      totalRecordCount: allItems.length,
      nextStartIndex: end,
    );
  }

  @override
  Future<BatchUpdateResult> setFavoriteForItems(
    AuthenticatedServer account,
    Iterable<String> itemIds, {
    required bool favorite,
  }) async {
    favoriteIds = itemIds.toSet();
    favoriteValue = favorite;
    return BatchUpdateResult(
      requestedIds: itemIds.toList(),
      failedIds: const [],
    );
  }

  @override
  Future<BatchUpdateResult> setPlayedForItems(
    AuthenticatedServer account,
    Iterable<String> itemIds, {
    required bool played,
  }) async {
    playedIds = itemIds.toSet();
    playedValue = played;
    return BatchUpdateResult(
      requestedIds: itemIds.toList(),
      failedIds: const [],
    );
  }

  final List<String> deletedIds = [];

  @override
  Future<void> deleteItem(AuthenticatedServer account, String itemId) async {
    deletedIds.add(itemId);
  }

  @override
  Future<MediaItem> getItem(
    AuthenticatedServer account,
    String itemId, {
    bool forceRefresh = false,
  }) async {
    return MediaItem(id: itemId, name: '电影 $itemId', kind: MediaItemKind.movie);
  }
}
