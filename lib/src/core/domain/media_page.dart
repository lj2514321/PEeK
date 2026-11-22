import 'package:embyplayer/src/core/domain/media_item.dart';

/// A single page of media items, shared by the server adapter and the local
/// library so both browse paths page the same way.
class MediaPage {
  const MediaPage({
    required this.items,
    required this.totalRecordCount,
    required this.nextStartIndex,
    this.rawItemCount,
  });

  final List<MediaItem> items;
  final int totalRecordCount;
  final int nextStartIndex;
  final int? rawItemCount;

  bool get hasMore => nextStartIndex < totalRecordCount;
}
