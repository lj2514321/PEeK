/// Shared filtering vocabulary for server and local libraries.
///
/// The server adapter maps these to Jellyfin/Emby query parameters while the
/// local library applies them in-process, so the enums live in `core/domain`
/// rather than in either feature.
library;

enum MediaLibrarySort {
  nameAscending,
  dateCreatedDescending,
  productionYearDescending,
  ratingDescending,
}

extension MediaLibrarySortApi on MediaLibrarySort {
  String get label => switch (this) {
    MediaLibrarySort.nameAscending => '名称 A–Z',
    MediaLibrarySort.dateCreatedDescending => '最近添加',
    MediaLibrarySort.productionYearDescending => '上映年份',
    MediaLibrarySort.ratingDescending => '评分最高',
  };

  String get apiSortBy => switch (this) {
    MediaLibrarySort.nameAscending => 'SortName',
    MediaLibrarySort.dateCreatedDescending => 'DateCreated,SortName',
    MediaLibrarySort.productionYearDescending => 'ProductionYear,SortName',
    MediaLibrarySort.ratingDescending => 'CommunityRating,SortName',
  };

  String get apiSortOrder => switch (this) {
    MediaLibrarySort.nameAscending => 'Ascending',
    _ => 'Descending',
  };
}

enum MediaLibraryKindFilter { all, movies, series, episodes }

extension MediaLibraryKindFilterApi on MediaLibraryKindFilter {
  String get label => switch (this) {
    MediaLibraryKindFilter.all => '全部类型',
    MediaLibraryKindFilter.movies => '电影',
    MediaLibraryKindFilter.series => '剧集',
    MediaLibraryKindFilter.episodes => '单集',
  };

  String? get apiTypes => switch (this) {
    MediaLibraryKindFilter.all => null,
    MediaLibraryKindFilter.movies => 'Movie,Video',
    MediaLibraryKindFilter.series => 'Series',
    MediaLibraryKindFilter.episodes => 'Episode',
  };
}

enum MediaResolutionFilter { all, res4k, res1080p, res720p }

extension MediaResolutionFilterApi on MediaResolutionFilter {
  String get label => switch (this) {
    MediaResolutionFilter.all => '全部画质',
    MediaResolutionFilter.res4k => '4K 超清',
    MediaResolutionFilter.res1080p => '1080P 高清',
    MediaResolutionFilter.res720p => '720P',
  };
}

enum MediaLibraryStatusFilter { all, unplayed, inProgress, played, favorites }

extension MediaLibraryStatusFilterApi on MediaLibraryStatusFilter {
  String get label => switch (this) {
    MediaLibraryStatusFilter.all => '全部状态',
    MediaLibraryStatusFilter.unplayed => '未观看',
    MediaLibraryStatusFilter.inProgress => '观看中',
    MediaLibraryStatusFilter.played => '已观看',
    MediaLibraryStatusFilter.favorites => '已收藏',
  };

  String? get apiFilter => switch (this) {
    MediaLibraryStatusFilter.unplayed => 'IsUnplayed',
    MediaLibraryStatusFilter.inProgress => 'IsResumable',
    MediaLibraryStatusFilter.played => 'IsPlayed',
    MediaLibraryStatusFilter.favorites => 'IsFavorite',
    MediaLibraryStatusFilter.all => null,
  };
}
