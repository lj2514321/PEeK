import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/media_library_exception.dart';

enum MediaSearchScope { all, movies, series, episodes, people }

extension MediaSearchScopeApi on MediaSearchScope {
  String get apiTypes => switch (this) {
    MediaSearchScope.all => 'Movie,Series,Episode,Video,Person',
    MediaSearchScope.movies => 'Movie,Video',
    MediaSearchScope.series => 'Series',
    MediaSearchScope.episodes => 'Episode',
    MediaSearchScope.people => 'Person',
  };

  bool get includesPeople =>
      this == MediaSearchScope.all || this == MediaSearchScope.people;
}

/// Outcome of a batch favorite/played write.
class BatchUpdateResult {
  const BatchUpdateResult({
    required this.requestedIds,
    required this.failedIds,
    this.error,
  });

  final List<String> requestedIds;
  final List<String> failedIds;

  /// The first failure, if any. [failedIds] may contain more than one item.
  final MediaLibraryException? error;

  Set<String> get succeededIds => requestedIds.toSet()..removeAll(failedIds);

  bool get isComplete => failedIds.isEmpty;

  int get succeededCount => requestedIds.length - failedIds.length;
}

/// Outcome of scanning all server media items for duplicate detection.
class DedupeFetchResult {
  const DedupeFetchResult({
    required this.items,
    required this.expectedTotalCount,
    required this.isComplete,
    this.error,
  });

  final List<MediaItem> items;
  final int expectedTotalCount;
  final bool isComplete;
  final MediaLibraryException? error;
}

class RemoteSubtitleInfo {
  const RemoteSubtitleInfo({
    required this.id,
    required this.name,
    required this.providerName,
    required this.format,
    this.comment,
  });

  factory RemoteSubtitleInfo.fromJson(Map<String, dynamic> json) {
    return RemoteSubtitleInfo(
      id: json['Id']?.toString() ?? '',
      name:
          json['Name']?.toString() ?? json['SubtitleId']?.toString() ?? '未知字幕',
      providerName: json['ProviderName']?.toString() ?? 'RemoteProvider',
      format: json['Format']?.toString() ?? 'srt',
      comment: json['Comment']?.toString(),
    );
  }

  final String id;
  final String name;
  final String providerName;
  final String format;
  final String? comment;
}
