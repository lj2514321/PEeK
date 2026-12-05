import 'dart:async';

import 'package:dio/dio.dart';
import 'package:embyplayer/src/core/domain/external_id_info.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/media_library_exception.dart';
import 'package:embyplayer/src/core/domain/media_library_filters.dart';
import 'package:embyplayer/src/core/domain/media_page.dart';
import 'package:embyplayer/src/core/domain/remote_search_result.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/network/emby_api_helpers.dart';
import 'package:embyplayer/src/core/network/server_connectivity_coordinator.dart';
import 'package:embyplayer/src/core/storage/media_cache_store.dart';
import 'package:embyplayer/src/core/utils/pinyin_matcher.dart';
import 'package:embyplayer/src/features/auth/data/quick_connect_service.dart';
import 'package:embyplayer/src/features/auth/domain/quick_connect.dart';
import 'package:embyplayer/src/features/servers/data/emby_media_item_parser.dart';
import 'package:embyplayer/src/features/servers/domain/media_library_models.dart';

export 'package:embyplayer/src/core/domain/media_library_exception.dart';
export 'package:embyplayer/src/core/domain/media_library_filters.dart';
export 'package:embyplayer/src/core/domain/media_page.dart';
export 'package:embyplayer/src/features/auth/domain/quick_connect.dart';
export 'package:embyplayer/src/features/servers/domain/media_library_models.dart';

class MediaLibraryService implements QuickConnectClient {
  MediaLibraryService(
    this._dio, [
    MediaCacheStore? cache,
    DateTime Function()? clock,
  ]) : _cache = cache ?? MemoryMediaCacheStore(),
       _clock = clock ?? DateTime.now,
       _quickConnect = QuickConnectService(_dio);

  final Dio _dio;
  final MediaCacheStore _cache;
  final DateTime Function() _clock;
  final QuickConnectService _quickConnect;
  final Set<String> _refreshingCacheKeys = {};
  final Map<String, Future<Map<String, dynamic>>> _inFlightRequests = {};

  static const _libraryCacheAge = Duration(minutes: 30);
  static const _itemPageCacheAge = Duration(minutes: 10);
  static const _detailCacheAge = Duration(minutes: 15);
  static const _similarCacheAge = Duration(minutes: 30);
  static const _searchCacheAge = Duration(minutes: 5);
  static const _homeFeedCacheAge = Duration(minutes: 5);
  static const _recommendationCacheAge = Duration(hours: 24);

  Future<List<MediaItem>> getLibraries(
    AuthenticatedServer account, {
    bool forceRefresh = false,
  }) async {
    final uri = _appendPath(
      account.server.apiBaseUri,
      'Users/${account.userId}/Views',
    );
    return (await _requestPage(
      uri,
      account,
      cacheAge: _libraryCacheAge,
      forceRefresh: forceRefresh,
    )).items;
  }

  Future<List<String>> getTags(
    AuthenticatedServer account, {
    String? parentId,
    bool forceRefresh = false,
  }) async {
    final query = <String, String>{
      'UserId': account.userId,
      if (parentId != null && parentId.isNotEmpty) 'ParentId': parentId,
      'EnableTotalRecordCount': 'true',
    };
    final uri = _appendPath(
      account.server.apiBaseUri,
      'Tags',
    ).replace(queryParameters: query);

    try {
      final data = await _requestJson(
        uri,
        account,
        cacheAge: const Duration(minutes: 10),
        allowListResponse: true,
        forceRefresh: forceRefresh,
        background: true,
      );
      final items = data['Items'];
      if (items is! List) return const [];
      return items
          .map(
            (item) => item is Map ? item['Name']?.toString() : item?.toString(),
          )
          .whereType<String>()
          .map((name) => name.trim())
          .where((name) => name.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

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
    final isBoxSetLibrary = collectionType?.trim().toLowerCase() == 'boxsets';
    final query = <String, String>{
      if (parentId != null && parentId.isNotEmpty) 'ParentId': parentId,
      'Recursive': 'true',
      'SortBy': sort.apiSortBy,
      'SortOrder': sort.apiSortOrder,
      'Fields':
          'Overview,PrimaryImageAspectRatio,ProductionYear,'
          'RunTimeTicks,UserData,Tags,Genres',
      'ImageTypeLimit': '1',
      'EnableImageTypes': 'Primary',
      'EnableUserData': 'true',
      'StartIndex': '$startIndex',
      'Limit': '$limit',
      'EnableTotalRecordCount': 'true',
      'CollapseBoxSetItems': collapseBoxSets ? 'true' : 'false',
      'GroupItemsIntoCollections': collapseBoxSets ? 'true' : 'false',
      if (!collapseBoxSets && !isBoxSetLibrary)
        'ExcludeItemTypes': 'Folder,BoxSet',
      if (kind.apiTypes != null) 'IncludeItemTypes': kind.apiTypes!,
      if (status.apiFilter != null) 'Filters': status.apiFilter!,
      if (minCommunityRating != null)
        'MinCommunityRating': '$minCommunityRating',
      if (resolution == MediaResolutionFilter.res4k) 'MinWidth': '3840',
      if (resolution == MediaResolutionFilter.res1080p) 'MinWidth': '1920',
      if (resolution == MediaResolutionFilter.res720p) 'MinWidth': '1280',
      if (productionYear != null) 'Years': '$productionYear',
      if (tag != null && tag.trim().isNotEmpty)
        'Tags': tag.trim()
      else if (tags != null && tags.isNotEmpty)
        'Tags': tags.join('|'),
    };
    final uri = _appendPath(
      account.server.apiBaseUri,
      'Users/${account.userId}/Items',
    ).replace(queryParameters: query);
    return _requestPage(
      uri,
      account,
      startIndex: startIndex,
      cacheAge: _itemPageCacheAge,
      forceRefresh: forceRefresh,
    );
  }

  Future<List<MediaItem>> fetchAllMediaForDedupe(
    AuthenticatedServer account, {
    String? parentId,
    void Function(int loaded, int total)? onProgress,
  }) async {
    final result = await fetchMediaForDedupe(
      account,
      parentId: parentId,
      onProgress: onProgress,
    );
    return result.items;
  }

  /// Fetches all library items for duplicate detection and reports whether all
  /// pages loaded without interruption.
  Future<DedupeFetchResult> fetchMediaForDedupe(
    AuthenticatedServer account, {
    String? parentId,
    void Function(int loaded, int total)? onProgress,
  }) async {
    final allItems = <MediaItem>[];
    var startIndex = 0;
    const pageSize = 300;
    int totalCount = 1;
    MediaLibraryException? error;
    var isComplete = true;

    try {
      while (startIndex < totalCount) {
        final query = <String, String>{
          if (parentId != null && parentId.isNotEmpty) 'ParentId': parentId,
          'Recursive': 'true',
          'IncludeItemTypes': 'Movie,Episode,Video',
          'Fields':
              'Overview,PrimaryImageAspectRatio,ProductionYear,RunTimeTicks,'
              'UserData,ProviderIds,MediaSources,MediaStreams,Path,People,ImageTags',
          'ImageTypeLimit': '1',
          'EnableImageTypes': 'Primary',
          'EnableUserData': 'true',
          'StartIndex': '$startIndex',
          'Limit': '$pageSize',
          'EnableTotalRecordCount': 'true',
        };
        final uri = _appendPath(
          account.server.apiBaseUri,
          'Users/${account.userId}/Items',
        ).replace(queryParameters: query);

        final page = await _requestPage(
          uri,
          account,
          startIndex: startIndex,
          cacheAge: Duration.zero,
          forceRefresh: true,
          receiveTimeout: const Duration(seconds: 45),
        );

        allItems.addAll(page.items);
        totalCount = page.totalRecordCount;
        startIndex += page.items.length;
        onProgress?.call(allItems.length, totalCount);

        if (page.items.isEmpty) break;
      }
    } on MediaLibraryException catch (e) {
      isComplete = false;
      error = e;
    } on DioException catch (e) {
      isComplete = false;
      error = _mapDioException(e);
    } catch (e) {
      isComplete = false;
      error = MediaLibraryException('媒体查重扫描中断：$e');
    }

    return DedupeFetchResult(
      items: List.unmodifiable(allItems),
      expectedTotalCount: totalCount,
      isComplete: isComplete,
      error: error,
    );
  }

  Future<MediaPage> getFavoriteItems(
    AuthenticatedServer account, {
    int startIndex = 0,
    int limit = 60,
    bool forceRefresh = false,
  }) async {
    final uri =
        _appendPath(
          account.server.apiBaseUri,
          'Users/${account.userId}/Items',
        ).replace(
          queryParameters: {
            'Recursive': 'true',
            'IncludeItemTypes': 'Movie,Series,Episode,Video,Audio',
            'Filters': 'IsFavorite',
            'SortBy': 'SortName',
            'SortOrder': 'Ascending',
            'Fields':
                'Overview,PrimaryImageAspectRatio,ProductionYear,'
                'RunTimeTicks,UserData',
            'ImageTypeLimit': '1',
            'EnableImageTypes': 'Primary',
            'EnableUserData': 'true',
            'StartIndex': '$startIndex',
            'Limit': '$limit',
            'EnableTotalRecordCount': 'true',
          },
        );
    return _requestPage(
      uri,
      account,
      startIndex: startIndex,
      cacheAge: _itemPageCacheAge,
      forceRefresh: forceRefresh,
    );
  }

  Future<MediaPage> getActors(
    AuthenticatedServer account, {
    String? parentId,
    int startIndex = 0,
    int limit = 60,
    bool forceRefresh = false,
  }) async {
    final query = <String, String>{
      'Recursive': 'true',
      'IncludeItemTypes': 'Movie,Series,Episode,Video',
      'Fields': 'People',
      'StartIndex': '$startIndex',
      'Limit': '$limit',
      'EnableTotalRecordCount': 'true',
      if (parentId != null && parentId.isNotEmpty) 'ParentId': parentId,
    };

    final itemsUri = _appendPath(
      account.server.apiBaseUri,
      'Users/${account.userId}/Items',
    ).replace(queryParameters: query);

    final page = await _requestPage(
      itemsUri,
      account,
      startIndex: startIndex,
      cacheAge: _itemPageCacheAge,
      forceRefresh: forceRefresh,
    );

    final Map<String, MediaItem> collectedActors = {};
    for (final item in page.items) {
      for (final person in item.people) {
        final key = person.id.isNotEmpty ? person.id : person.name;
        if (key.isNotEmpty && !collectedActors.containsKey(key)) {
          collectedActors[key] = MediaItem(
            id: person.id,
            name: person.name,
            kind: MediaItemKind.person,
            imageUri: person.imageUri,
            imageHeaders: person.imageHeaders,
          );
        }
      }
    }

    final itemsList = collectedActors.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    return MediaPage(
      items: itemsList,
      totalRecordCount: page.totalRecordCount > itemsList.length
          ? page.totalRecordCount
          : itemsList.length,
      nextStartIndex: page.nextStartIndex,
      rawItemCount: page.rawItemCount,
    );
  }

  Future<MediaPage> search(
    AuthenticatedServer account, {
    required String query,
    MediaSearchScope scope = MediaSearchScope.all,
    int startIndex = 0,
    int limit = 40,
    bool forceRefresh = false,
  }) async {
    final normalizedQuery = query.trim();
    if (normalizedQuery.isEmpty) {
      return const MediaPage(items: [], totalRecordCount: 0, nextStartIndex: 0);
    }
    final uri = _appendPath(account.server.apiBaseUri, 'Search/Hints').replace(
      queryParameters: {
        'SearchTerm': normalizedQuery,
        'UserId': account.userId,
        'StartIndex': '$startIndex',
        'Limit': '$limit',
        'IncludeItemTypes': scope.apiTypes,
        'IncludeMedia': '${scope != MediaSearchScope.people}',
        'IncludePeople': '${scope.includesPeople}',
      },
    );
    try {
      final data = await _requestJson(
        uri,
        account,
        cacheAge: _searchCacheAge,
        forceRefresh: forceRefresh,
      );
      final rawHints = data['SearchHints'];
      if (rawHints is! List) {
        throw const MediaLibraryException('服务器返回了无法识别的搜索结果。');
      }
      var items = rawHints
          .whereType<Map<String, dynamic>>()
          .map((hint) => _parseSearchHint(hint, account))
          .where((item) => item.id.isNotEmpty && item.name.isNotEmpty)
          .toList(growable: true);

      // Pinyin shorthand fallback (e.g., query 'zxc' -> matches '周星驰' if server Search/Hints returned 0)
      if (items.isEmpty &&
          RegExp(r'^[a-zA-Z]{1,12}$').hasMatch(normalizedQuery)) {
        final candidates = await _getPinyinSearchCandidates(
          account,
          scope: scope,
        );
        final pinyinMatched = candidates
            .where((item) => PinyinMatcher.matches(item.name, normalizedQuery))
            .toList();
        if (pinyinMatched.isNotEmpty) {
          items = pinyinMatched;
        }
      }

      return MediaPage(
        items: items,
        totalRecordCount:
            _readInt(data['TotalRecordCount']) ?? startIndex + items.length,
        nextStartIndex: startIndex + items.length,
      );
    } on MediaLibraryException {
      rethrow;
    } on DioException catch (error) {
      throw _mapDioException(error);
    }
  }

  Future<List<MediaItem>> _getPinyinSearchCandidates(
    AuthenticatedServer account, {
    MediaSearchScope scope = MediaSearchScope.all,
  }) async {
    final uri =
        _appendPath(
          account.server.apiBaseUri,
          'Users/${account.userId}/Items',
        ).replace(
          queryParameters: {
            'Recursive': 'true',
            'Fields': 'Overview,ProductionYear,UserData',
            'IncludeItemTypes': scope == MediaSearchScope.people
                ? 'Person'
                : (scope.apiTypes),
            'Limit': '200',
          },
        );
    try {
      final data = await _requestJson(
        uri,
        account,
        cacheAge: _searchCacheAge,
        forceRefresh: false,
      );
      final items = data['Items'];
      if (items is! List) return const [];
      return items
          .whereType<Map<String, dynamic>>()
          .map((item) => _parseItem(item, account))
          .where((item) => item.id.isNotEmpty && item.name.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<List<RemoteSubtitleInfo>> searchRemoteSubtitles(
    AuthenticatedServer account, {
    required String itemId,
    String language = 'chi',
  }) async {
    final uri = _appendPath(
      account.server.apiBaseUri,
      'Items/$itemId/RemoteSearch/Subtitles/$language',
    );
    try {
      final data = await _requestJson(
        uri,
        account,
        cacheAge: Duration.zero,
        forceRefresh: true,
        allowListResponse: true,
        receiveTimeout: const Duration(seconds: 30),
      );
      final items = data['Items'];
      if (items is! List) return const [];
      return items
          .whereType<Map<String, dynamic>>()
          .map((json) => RemoteSubtitleInfo.fromJson(json))
          .where((sub) => sub.id.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<bool> downloadRemoteSubtitle(
    AuthenticatedServer account, {
    required String itemId,
    required String subtitleId,
  }) async {
    final uri = _appendPath(
      account.server.apiBaseUri,
      'Items/$itemId/RemoteSearch/Subtitles/$subtitleId',
    );
    try {
      await _dio.post(
        uri.toString(),
        options: Options(
          headers: _authHeaders(account.accessToken, account),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<QuickConnectInitResult?> initiateQuickConnect(Uri serverUri) =>
      _quickConnect.initiateQuickConnect(serverUri);

  @override
  Future<QuickConnectStateResult?> checkQuickConnectState(
    Uri serverUri,
    String secret,
  ) => _quickConnect.checkQuickConnectState(serverUri, secret);

  Future<MediaPage> getItemsForPerson(
    AuthenticatedServer account, {
    required String personId,
    int startIndex = 0,
    int limit = 40,
    bool forceRefresh = false,
  }) async {
    final uri =
        _appendPath(
          account.server.apiBaseUri,
          'Users/${account.userId}/Items',
        ).replace(
          queryParameters: {
            'PersonIds': personId,
            'Recursive': 'true',
            'IncludeItemTypes': 'Movie,Series,Episode,Video',
            'SortBy': 'ProductionYear,SortName',
            'SortOrder': 'Descending',
            'Fields':
                'Overview,PrimaryImageAspectRatio,ProductionYear,'
                'RunTimeTicks,UserData',
            'ImageTypeLimit': '1',
            'EnableImageTypes': 'Primary',
            'EnableTotalRecordCount': 'true',
            'StartIndex': '$startIndex',
            'Limit': '$limit',
          },
        );
    return _requestPage(
      uri,
      account,
      startIndex: startIndex,
      cacheAge: _searchCacheAge,
      forceRefresh: forceRefresh,
    );
  }

  Future<List<MediaItem>> getEpisodesForSeries(
    AuthenticatedServer account, {
    required String seriesId,
    bool forceRefresh = false,
  }) async {
    final uri =
        _appendPath(
          account.server.apiBaseUri,
          'Users/${account.userId}/Items',
        ).replace(
          queryParameters: {
            'ParentId': seriesId,
            'Recursive': 'true',
            'IncludeItemTypes': 'Episode',
            'IsMissing': 'false',
            'SortBy': 'SortName',
            'SortOrder': 'Ascending',
            'Fields':
                'Overview,PrimaryImageAspectRatio,ProductionYear,'
                'RunTimeTicks,UserData,ParentId,SeriesId,SeriesName,'
                'IndexNumber,ParentIndexNumber',
            'ImageTypeLimit': '1',
            'EnableImageTypes': 'Primary',
            'EnableUserData': 'true',
            'EnableTotalRecordCount': 'true',
            'StartIndex': '0',
            'Limit': '10000',
          },
        );
    final page = await _requestPage(
      uri,
      account,
      cacheAge: _itemPageCacheAge,
      forceRefresh: forceRefresh,
      receiveTimeout: const Duration(seconds: 30),
    );
    return page.items
        .where((item) => item.kind == MediaItemKind.episode)
        .toList(growable: false);
  }

  Future<List<MediaItem>> getResumeItems(
    AuthenticatedServer account, {
    int limit = 18,
    bool forceRefresh = false,
    bool excludeActiveSessions = true,
  }) async {
    final query = <String, String>{
      'UserId': account.userId,
      'MediaTypes': 'Video',
      'IncludeItemTypes': 'Movie,Episode,Video',
      'Fields':
          'Overview,PrimaryImageAspectRatio,ProductionYear,'
          'RunTimeTicks,UserData,ParentId,SeriesId,SeriesName,'
          'IndexNumber,ParentIndexNumber',
      'ImageTypeLimit': '1',
      'EnableImageTypes': 'Primary,Backdrop',
      'EnableImages': 'true',
      'EnableUserData': 'true',
      'ExcludeActiveSessions': excludeActiveSessions ? 'true' : 'false',
      'StartIndex': '0',
      'Limit': '$limit',
      'EnableTotalRecordCount': 'true',
    };
    final uri = _appendPath(
      account.server.apiBaseUri,
      'Users/${account.userId}/Items/Resume',
    ).replace(queryParameters: query);
    try {
      return (await _requestPage(
        uri,
        account,
        cacheAge: _homeFeedCacheAge,
        forceRefresh: forceRefresh,
      )).items;
    } on MediaLibraryException catch (error) {
      if (error.statusCode != 400 && error.statusCode != 404) rethrow;
      final fallbackUri =
          _appendPath(
            account.server.apiBaseUri,
            'Users/${account.userId}/Items',
          ).replace(
            queryParameters: {
              ...query,
              'Recursive': 'true',
              'Filters': 'IsResumable',
              'SortBy': 'DatePlayed',
              'SortOrder': 'Descending',
            },
          );
      return (await _requestPage(
        fallbackUri,
        account,
        cacheAge: _homeFeedCacheAge,
        forceRefresh: forceRefresh,
      )).items;
    }
  }

  Future<List<MediaItem>> getLatestMovies(
    AuthenticatedServer account, {
    int limit = 18,
    String? parentId,
    bool forceRefresh = false,
  }) {
    return _getLatestItems(
      account,
      includeItemTypes: 'Movie',
      limit: limit,
      parentId: parentId,
      forceRefresh: forceRefresh,
    );
  }

  Future<List<MediaItem>> getLatestEpisodes(
    AuthenticatedServer account, {
    int limit = 18,
    bool forceRefresh = false,
  }) {
    return _getLatestItems(
      account,
      includeItemTypes: 'Episode',
      limit: limit,
      forceRefresh: forceRefresh,
    );
  }

  Future<List<MediaItem>> getRecommendations(
    AuthenticatedServer account, {
    int limit = 6,
    bool forceRefresh = false,
  }) async {
    final uri = _appendPath(account.server.apiBaseUri, 'Items/Suggestions')
        .replace(
          queryParameters: {
            'UserId': account.userId,
            'MediaType': 'Video',
            'Type': 'Movie,Episode,Video',
            'StartIndex': '0',
            'Limit': '$limit',
            'EnableTotalRecordCount': 'true',
          },
        );
    try {
      return (await _requestPage(
        uri,
        account,
        cacheAge: _recommendationCacheAge,
        forceRefresh: forceRefresh,
        cacheForCurrentDay: true,
        refreshCachedInBackground: false,
      )).items;
    } on MediaLibraryException catch (error) {
      if (error.statusCode != 400 && error.statusCode != 404) rethrow;
      final fallbackUri =
          _appendPath(
            account.server.apiBaseUri,
            'Users/${account.userId}/Items',
          ).replace(
            queryParameters: {
              'Recursive': 'true',
              'IncludeItemTypes': 'Movie,Episode,Video',
              'MediaTypes': 'Video',
              'SortBy': 'Random',
              'Filters': 'IsNotFolder',
              'Fields':
                  'Overview,PrimaryImageAspectRatio,ProductionYear,'
                  'RunTimeTicks,UserData,ParentId,SeriesId,SeriesName,'
                  'IndexNumber,ParentIndexNumber',
              'ImageTypeLimit': '1',
              'EnableImageTypes': 'Primary,Backdrop',
              'EnableImages': 'true',
              'EnableUserData': 'true',
              'StartIndex': '0',
              'Limit': '$limit',
              'EnableTotalRecordCount': 'true',
            },
          );
      return (await _requestPage(
        fallbackUri,
        account,
        cacheAge: _recommendationCacheAge,
        forceRefresh: forceRefresh,
        cacheForCurrentDay: true,
        refreshCachedInBackground: false,
      )).items;
    }
  }

  Future<List<MediaItem>> _getLatestItems(
    AuthenticatedServer account, {
    required String includeItemTypes,
    required int limit,
    String? parentId,
    required bool forceRefresh,
  }) async {
    final uri =
        _appendPath(
          account.server.apiBaseUri,
          'Users/${account.userId}/Items/Latest',
        ).replace(
          queryParameters: {
            'IncludeItemTypes': includeItemTypes,
            'MediaTypes': 'Video',
            'Fields':
                'Overview,PrimaryImageAspectRatio,ProductionYear,'
                'RunTimeTicks,UserData,ParentId,SeriesId,SeriesName,'
                'IndexNumber,ParentIndexNumber',
            'ImageTypeLimit': '1',
            'EnableImageTypes': 'Primary,Backdrop',
            'EnableImages': 'true',
            'EnableUserData': 'true',
            'GroupItems': 'false',
            'Limit': '$limit',
            if (parentId != null && parentId.isNotEmpty) 'ParentId': parentId,
          },
        );
    return (await _requestPage(
      uri,
      account,
      cacheAge: _homeFeedCacheAge,
      forceRefresh: forceRefresh,
      allowListResponse: true,
    )).items;
  }

  Future<MediaItem> getItem(
    AuthenticatedServer account,
    String itemId, {
    bool forceRefresh = false,
  }) async {
    final uri = _appendPath(
      account.server.apiBaseUri,
      'Users/${account.userId}/Items/$itemId',
    );
    try {
      final data = await _requestJson(
        uri,
        account,
        cacheAge: _detailCacheAge,
        forceRefresh: forceRefresh,
      );
      return _parseItem(data, account);
    } on MediaLibraryException {
      rethrow;
    } on DioException catch (error) {
      throw _mapDioException(error);
    }
  }

  Future<List<MediaItem>> getSimilar(
    AuthenticatedServer account,
    String itemId, {
    int limit = 12,
    bool forceRefresh = false,
  }) async {
    final uri = _appendPath(account.server.apiBaseUri, 'Items/$itemId/Similar')
        .replace(
          queryParameters: {
            'UserId': account.userId,
            'Limit': '$limit',
            'Fields':
                'Overview,PrimaryImageAspectRatio,ProductionYear,RunTimeTicks,UserData',
          },
        );
    return (await _requestPage(
      uri,
      account,
      cacheAge: _similarCacheAge,
      forceRefresh: forceRefresh,
    )).items;
  }

  Future<List<MediaItem>> getCollectionsForItem(
    AuthenticatedServer account,
    String itemId, {
    bool forceRefresh = false,
  }) async {
    // 1. Primary endpoint: GET /Items/{itemId}/Collections?userId={userId} (Jellyfin standard)
    final collectionsUri =
        _appendPath(
          account.server.apiBaseUri,
          'Items/$itemId/Collections',
        ).replace(
          queryParameters: {
            'UserId': account.userId,
            'Fields':
                'Overview,PrimaryImageAspectRatio,ProductionYear,RunTimeTicks,UserData',
          },
        );

    try {
      final page = await _requestPage(
        collectionsUri,
        account,
        cacheAge: _detailCacheAge,
        forceRefresh: forceRefresh,
        background: true,
      );
      if (page.items.isNotEmpty) {
        return page.items;
      }
    } on Object {
      // Fall through to Ancestors fallback
    }

    // 2. Fallback endpoint: GET /Items/{itemId}/Ancestors?userId={userId} (Emby / compatibility)
    try {
      final ancestorsUri = _appendPath(
        account.server.apiBaseUri,
        'Items/$itemId/Ancestors',
      ).replace(queryParameters: {'UserId': account.userId});
      final data = await _requestJson(
        ancestorsUri,
        account,
        cacheAge: _detailCacheAge,
        forceRefresh: forceRefresh,
        allowListResponse: true,
        background: true,
      );
      final rawItems = data['Items'];
      if (rawItems is List) {
        final boxSets = rawItems
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .where((m) {
              final type = m['Type']?.toString().toLowerCase();
              final collType = m['CollectionType']?.toString().toLowerCase();
              return type == 'boxset' || collType == 'boxsets';
            })
            .map((m) => _parseItem(m, account))
            .where((it) => it.id.isNotEmpty && it.name.isNotEmpty)
            .toList(growable: false);
        if (boxSets.isNotEmpty) {
          return boxSets;
        }
      }
    } on Object {
      // Ignore fallback failures
    }

    return const [];
  }

  Future<List<MediaItem>> getCollectionItems(
    AuthenticatedServer account,
    String collectionId, {
    int limit = 50,
    bool forceRefresh = false,
  }) async {
    final page = await getItems(
      account,
      parentId: collectionId,
      limit: limit,
      forceRefresh: forceRefresh,
    );
    return page.items;
  }

  Future<void> setFavorite(
    AuthenticatedServer account,
    String itemId, {
    required bool favorite,
  }) async {
    final result = await setFavoriteForItems(account, [
      itemId,
    ], favorite: favorite);
    final error = result.error;
    if (error != null) throw error;
  }

  Future<void> setPlayed(
    AuthenticatedServer account,
    String itemId, {
    required bool played,
  }) async {
    final result = await setPlayedForItems(account, [itemId], played: played);
    final error = result.error;
    if (error != null) throw error;
  }

  Future<BatchUpdateResult> setFavoriteForItems(
    AuthenticatedServer account,
    Iterable<String> itemIds, {
    required bool favorite,
  }) {
    return _setUserItemsState(
      account,
      itemIds,
      pathSegment: 'FavoriteItems',
      enabled: favorite,
    );
  }

  Future<BatchUpdateResult> setPlayedForItems(
    AuthenticatedServer account,
    Iterable<String> itemIds, {
    required bool played,
  }) {
    return _setUserItemsState(
      account,
      itemIds,
      pathSegment: 'PlayedItems',
      enabled: played,
    );
  }

  Future<BatchUpdateResult> _setUserItemsState(
    AuthenticatedServer account,
    Iterable<String> itemIds, {
    required String pathSegment,
    required bool enabled,
  }) async {
    final ids = itemIds.where((id) => id.isNotEmpty).toSet().toList();
    if (ids.isEmpty) {
      return const BatchUpdateResult(requestedIds: [], failedIds: []);
    }
    final failedIds = <String>[];
    MediaLibraryException? firstError;
    try {
      for (var start = 0; start < ids.length; start += 4) {
        final end = (start + 4).clamp(0, ids.length);
        await Future.wait(
          ids.sublist(start, end).map((itemId) async {
            try {
              final uri = _appendPath(
                account.server.apiBaseUri,
                'Users/${account.userId}/$pathSegment/$itemId',
              );
              final options = Options(
                headers: _authHeaders(account.accessToken, account),
              );
              if (enabled) {
                await _dio.postUri<void>(uri, options: options);
              } else {
                await _dio.deleteUri<void>(uri, options: options);
              }
            } on DioException catch (error) {
              failedIds.add(itemId);
              firstError ??= _mapDioException(error);
            } on Object catch (error) {
              failedIds.add(itemId);
              firstError ??= MediaLibraryException('批量操作失败：$error');
            }
          }),
        );
      }
    } finally {
      try {
        await _cache.clear(preserveRecommendations: true);
      } on Object {
        // User state is already updated; cache cleanup must not report failure.
      }
    }
    return BatchUpdateResult(
      requestedIds: List.unmodifiable(ids),
      failedIds: List.unmodifiable(failedIds),
      error: firstError,
    );
  }

  Future<void> deleteItem(AuthenticatedServer account, String itemId) async {
    final uri = _appendPath(account.server.apiBaseUri, 'Items/$itemId');
    try {
      await _dio.deleteUri<void>(
        uri,
        options: Options(headers: _authHeaders(account.accessToken, account)),
      );
      try {
        await _cache.clear(preserveRecommendations: true);
      } on Object {
        // Ignore cache clear error
      }
    } on DioException catch (error) {
      throw _mapDioException(error);
    }
  }

  Future<List<ExternalIdInfo>> getExternalIdInfos(
    AuthenticatedServer account, {
    required String itemId,
  }) async {
    final uri = _appendPath(
      account.server.apiBaseUri,
      'Items/$itemId/ExternalIdInfos',
    );
    try {
      final response = await _dio.getUri<Object?>(
        uri,
        options: Options(
          headers: _authHeaders(account.accessToken, account),
          extra: const {
            ServerConnectivityInterceptor.backgroundRequestKey: true,
          },
        ),
      );
      final payload = response.data;
      final List<dynamic>? list = switch (payload) {
        List<dynamic>() => payload,
        Map<String, dynamic>() when payload['Items'] is List =>
          payload['Items'] as List<dynamic>,
        _ => null,
      };
      if (list == null) return const [];
      return list
          .whereType<Map>()
          .map((m) => ExternalIdInfo.fromJson(Map<String, dynamic>.from(m)))
          .where((info) => info.key.isNotEmpty)
          .toList(growable: false);
    } on Object {
      return const [];
    }
  }

  Future<List<RemoteSearchResult>> searchRemoteMetadata(
    AuthenticatedServer account, {
    required String itemId,
    required MediaItemKind kind,
    required String name,
    int? year,
    Map<String, String>? providerIds,
  }) async {
    final typeSegment = switch (kind) {
      MediaItemKind.movie => 'Movie',
      MediaItemKind.series => 'Series',
      MediaItemKind.episode => 'Episode',
      MediaItemKind.season => 'Season',
      MediaItemKind.folder => 'BoxSet',
      _ => 'Movie',
    };
    final uri = _appendPath(
      account.server.apiBaseUri,
      'Items/RemoteSearch/$typeSegment',
    );
    final searchInfo = <String, dynamic>{
      'Name': name.trim(),
      if (year != null && year > 0) 'Year': year,
      if (providerIds != null && providerIds.isNotEmpty)
        'ProviderIds': providerIds,
    };
    final requestBody = <String, dynamic>{
      'SearchInfo': searchInfo,
      'ItemId': itemId,
    };

    try {
      final response = await _dio.postUri<Object?>(
        uri,
        data: requestBody,
        options: Options(
          headers: _authHeaders(account.accessToken, account),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );
      final payload = response.data;
      final List<dynamic>? list = switch (payload) {
        List<dynamic>() => payload,
        Map<String, dynamic>() when payload['Items'] is List =>
          payload['Items'] as List<dynamic>,
        _ => null,
      };
      if (list == null) return const [];
      return list
          .whereType<Map>()
          .map((m) => RemoteSearchResult.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false);
    } on DioException catch (error) {
      throw _mapDioException(error);
    }
  }

  Future<void> applyRemoteMetadata(
    AuthenticatedServer account, {
    required String itemId,
    required RemoteSearchResult result,
    bool replaceAllImages = true,
  }) async {
    final query = <String, String>{
      'ReplaceAllImages': replaceAllImages ? 'true' : 'false',
    };
    final uri = _appendPath(
      account.server.apiBaseUri,
      'Items/RemoteSearch/Apply/$itemId',
    ).replace(queryParameters: query);

    try {
      await _dio.postUri<void>(
        uri,
        data: result.rawPayload,
        options: Options(
          headers: _authHeaders(account.accessToken, account),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );
      try {
        await _cache.clear(preserveRecommendations: true);
      } on Object {
        // Cache cleanup must not block on error.
      }
    } on DioException catch (error) {
      throw _mapDioException(error);
    }
  }

  /// Clears the internal HTTP cache so that subsequent requests fetch fresh data.
  Future<void> invalidateCache() async {
    try {
      await _cache.clear(preserveRecommendations: true);
    } on Object {
      // Cache cleanup must not block on error.
    }
  }

  Future<MediaPage> _requestPage(
    Uri uri,
    AuthenticatedServer account, {
    int startIndex = 0,
    required Duration cacheAge,
    bool forceRefresh = false,
    bool allowListResponse = false,
    bool cacheForCurrentDay = false,
    bool refreshCachedInBackground = true,
    Duration? receiveTimeout,
    bool background = false,
  }) async {
    try {
      final data = await _requestJson(
        uri,
        account,
        cacheAge: cacheAge,
        forceRefresh: forceRefresh,
        allowListResponse: allowListResponse,
        cacheForCurrentDay: cacheForCurrentDay,
        refreshCachedInBackground: refreshCachedInBackground,
        receiveTimeout: receiveTimeout,
        background: background,
      );
      final rawItems = data['Items'];
      if (rawItems is! List) {
        throw const MediaLibraryException('服务器返回了无法识别的媒体库数据。');
      }

      final items = rawItems
          .whereType<Map<String, dynamic>>()
          .map((item) => _parseItem(item, account))
          .where((item) => item.id.isNotEmpty && item.name.isNotEmpty)
          .toList(growable: false);
      return MediaPage(
        items: items,
        totalRecordCount:
            _readInt(data['TotalRecordCount']) ?? startIndex + rawItems.length,
        nextStartIndex: startIndex + rawItems.length,
        rawItemCount: rawItems.length,
      );
    } on MediaLibraryException {
      rethrow;
    } on DioException catch (error) {
      throw _mapDioException(error);
    }
  }

  Future<Map<String, dynamic>> _requestJson(
    Uri uri,
    AuthenticatedServer account, {
    required Duration cacheAge,
    required bool forceRefresh,
    bool allowListResponse = false,
    bool cacheForCurrentDay = false,
    bool refreshCachedInBackground = true,
    Duration? receiveTimeout,
    bool background = false,
  }) async {
    final cacheKey = _cacheKey(account, uri);
    if (!forceRefresh) {
      final cached = await _readCache(
        cacheKey,
        maxAge: cacheForCurrentDay ? null : cacheAge,
      );
      if (cached != null &&
          (!cacheForCurrentDay || _isStoredToday(cached.storedAt))) {
        if (refreshCachedInBackground) {
          _refreshInBackground(
            cacheKey,
            uri,
            account,
            allowListResponse: allowListResponse,
            receiveTimeout: receiveTimeout,
          );
        }
        return cached.payload;
      }
    }

    try {
      return await _fetchAndCache(
        cacheKey,
        uri,
        account,
        allowListResponse: allowListResponse,
        receiveTimeout: receiveTimeout,
        background: background,
      );
    } on DioException {
      if (!forceRefresh) {
        final stale = await _readCache(cacheKey);
        if (stale != null) return stale.payload;
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _fetchAndCache(
    String cacheKey,
    Uri uri,
    AuthenticatedServer account, {
    bool allowListResponse = false,
    Duration? receiveTimeout,
    bool background = false,
  }) async {
    final existing = _inFlightRequests[cacheKey];
    if (existing != null) return existing;
    final future = _executeFetchAndCache(
      cacheKey,
      uri,
      account,
      allowListResponse: allowListResponse,
      receiveTimeout: receiveTimeout,
      background: background,
    );
    _inFlightRequests[cacheKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightRequests[cacheKey], future)) {
        _inFlightRequests.remove(cacheKey);
      }
    }
  }

  Future<Map<String, dynamic>> _executeFetchAndCache(
    String cacheKey,
    Uri uri,
    AuthenticatedServer account, {
    bool allowListResponse = false,
    Duration? receiveTimeout,
    bool background = false,
  }) async {
    final response = await _dio.getUri<Object?>(
      uri,
      options: Options(
        headers: _authHeaders(account.accessToken, account),
        receiveTimeout: receiveTimeout,
        extra: background
            ? const {ServerConnectivityInterceptor.backgroundRequestKey: true}
            : null,
      ),
    );
    final payload = response.data;
    final Map<String, dynamic>? data = switch (payload) {
      Map<String, dynamic>() => payload,
      Map() => Map<String, dynamic>.from(payload),
      List() when allowListResponse => <String, dynamic>{'Items': payload},
      _ => null,
    };
    if (data == null) {
      throw const MediaLibraryException('服务器返回了无法识别的媒体数据。');
    }
    try {
      await _cache.write(cacheKey, data);
    } on Object {
      // Cache writes are an optimization and must not block fresh data.
    }
    return data;
  }

  void _refreshInBackground(
    String cacheKey,
    Uri uri,
    AuthenticatedServer account, {
    bool allowListResponse = false,
    Duration? receiveTimeout,
  }) {
    if (!_refreshingCacheKeys.add(cacheKey)) return;
    unawaited(
      _executeFetchAndCache(
            cacheKey,
            uri,
            account,
            allowListResponse: allowListResponse,
            receiveTimeout: receiveTimeout,
            background: true,
          )
          .catchError((_) => <String, dynamic>{})
          .whenComplete(() => _refreshingCacheKeys.remove(cacheKey)),
    );
  }

  Future<MediaCacheEntry?> _readCache(
    String cacheKey, {
    Duration? maxAge,
  }) async {
    try {
      return await _cache.read(cacheKey, maxAge: maxAge);
    } on Object {
      return null;
    }
  }

  bool _isStoredToday(DateTime storedAt) {
    final stored = storedAt.toLocal();
    final now = _clock().toLocal();
    return stored.year == now.year &&
        stored.month == now.month &&
        stored.day == now.day;
  }

  String _cacheKey(AuthenticatedServer account, Uri uri) {
    return '${account.server.serverId}:${account.userId}:${uri.toString()}';
  }

  MediaItem _parseItem(Map<String, dynamic> data, AuthenticatedServer account) {
    return EmbyMediaItemParser.parseItem(data, account);
  }

  MediaItem _parseSearchHint(
    Map<String, dynamic> data,
    AuthenticatedServer account,
  ) {
    return EmbyMediaItemParser.parseSearchHint(data, account);
  }

  MediaLibraryException _mapDioException(DioException error) {
    final status = error.response?.statusCode;
    if (status == 401 || status == 403) {
      return MediaLibraryException(
        '登录凭据已失效，请重新登录服务器。',
        authenticationExpired: true,
        statusCode: status,
      );
    }
    if (status != null) {
      return MediaLibraryException(
        '媒体服务器返回错误（HTTP $status）。',
        statusCode: status,
      );
    }
    final message = switch (error.type) {
      DioExceptionType.connectionTimeout => '连接媒体服务器超时，请检查服务器地址或网络状态后重试。',
      DioExceptionType.receiveTimeout => '媒体服务器响应超时，请稍后重试。',
      DioExceptionType.sendTimeout => '向媒体服务器发送请求超时，请检查网络后重试。',
      DioExceptionType.badCertificate => '媒体服务器 HTTPS 证书校验失败，请检查服务器证书配置。',
      _ => '无法连接媒体服务器，请检查网络后重试。',
    };
    return MediaLibraryException(message, statusCode: status);
  }

  Map<String, String> _authHeaders(
    String token, [
    AuthenticatedServer? account,
  ]) {
    if (account != null && account.accessToken == token) {
      return EmbyApiHelpers.authenticatedHeaders(account);
    }
    final deviceId = account?.deviceId ?? '';
    final kind = account?.server.kind ?? ServerKind.jellyfin;
    final authValue = deviceId.isNotEmpty
        ? EmbyApiHelpers.authorizationHeaderValue(kind, deviceId, token: token)
        : 'MediaBrowser Token="$token"';
    return {
      'Authorization': authValue,
      'X-Emby-Token': token,
      'X-MediaBrowser-Token': token,
    };
  }

  Uri _appendPath(Uri base, String path) =>
      EmbyApiHelpers.appendPath(base, path);

  int? _readInt(Object? value) => EmbyApiHelpers.readInt(value);
}
