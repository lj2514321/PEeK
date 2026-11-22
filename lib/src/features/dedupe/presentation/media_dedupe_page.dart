import 'package:embyplayer/src/app/app_providers.dart';
import 'package:embyplayer/src/app/app_routes.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/presentation/app_glass.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:embyplayer/src/core/utils/media_formatters.dart';
import 'package:embyplayer/src/features/dedupe/data/duplicate_detector_service.dart';
import 'package:embyplayer/src/features/dedupe/data/duplicate_ignored_store.dart';
import 'package:embyplayer/src/features/dedupe/domain/duplicate_media_group.dart';
import 'package:embyplayer/src/features/dedupe/presentation/dedupe_group_card.dart';
import 'package:embyplayer/src/features/dedupe/presentation/dedupe_summary_widgets.dart';
import 'package:embyplayer/src/features/player/data/external_player_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MediaDedupePage extends ConsumerStatefulWidget {
  const MediaDedupePage({
    super.key,
    required this.account,
    this.initialItems = const [],
    this.libraryId,
    this.libraryName,
  });

  final AuthenticatedServer? account;
  final List<MediaItem> initialItems;
  final String? libraryId;
  final String? libraryName;

  @override
  ConsumerState<MediaDedupePage> createState() => _MediaDedupePageState();
}

class _MediaDedupePageState extends ConsumerState<MediaDedupePage> {
  final _scrollController = SmoothScrollController();
  List<DuplicateMediaGroup> _groups = [];
  Set<String> _ignoredGroupIds = {};
  bool _scanning = false;
  int _scannedItemCount = 0;
  int _totalItemCount = 0;
  String _scanProgressMessage = '准备扫描媒体库...';
  String? _scanWarning;
  String _selectedFilter = 'all'; // 'all', 'movie', 'series', 'local'

  @override
  void initState() {
    super.initState();
    _initAndScan();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initAndScan() async {
    setState(() {
      _scanning = true;
      _scannedItemCount = 0;
      _totalItemCount = 0;
      _scanWarning = null;
      _scanProgressMessage = '正在读取查重白名单配置...';
    });
    final ignoredStore = ref.read(duplicateIgnoredStoreProvider);
    _ignoredGroupIds = await ignoredStore.read();

    List<MediaItem> itemsToScan = [];
    String? scanWarning;

    if (widget.account != null) {
      try {
        final libraryService = ref.read(mediaLibraryProvider);
        setState(() => _scanProgressMessage = '正在全面拉取媒体库所有条目及演职员元数据...');
        final fetchResult = await libraryService.fetchMediaForDedupe(
          widget.account!,
          parentId: widget.libraryId,
          onProgress: (loaded, total) {
            if (mounted) {
              setState(() {
                _scannedItemCount = loaded;
                _totalItemCount = total;
                _scanProgressMessage = '正在遍历媒体条目: 已拉取 $loaded / $total 项...';
              });
            }
          },
        );
        itemsToScan = fetchResult.items;
        if (!fetchResult.isComplete) {
          scanWarning =
              '扫描未完全完成（已拉取 ${fetchResult.items.length} / ${fetchResult.expectedTotalCount} 项）：'
              '${fetchResult.error?.message ?? '请检查网络连接后重新扫描'}';
        }
      } catch (e) {
        itemsToScan = widget.initialItems;
        scanWarning = '扫描失败，仅基于已缓存条目分析：$e';
      }
    } else {
      itemsToScan = widget.initialItems;
    }

    if (mounted) {
      setState(() => _scanProgressMessage = '正在运行多维特征聚类算法（比对封面、主演、片长与番号）...');
    }

    final detector = ref.read(duplicateDetectorServiceProvider);
    final detected = detector.findDuplicates(
      itemsToScan,
      ignoredGroupIds: _ignoredGroupIds,
    );

    if (mounted) {
      setState(() {
        _scannedItemCount = itemsToScan.length;
        _groups = detected;
        _scanWarning = scanWarning;
        _scanning = false;
      });
    }
  }

  int get _totalSelectedDeleteCount {
    return _groups.fold<int>(0, (sum, g) => sum + g.selectedDeleteIds.length);
  }

  int get _totalSelectedDeleteBytes {
    var total = 0;
    for (final g in _groups) {
      for (final it in g.items) {
        if (g.selectedDeleteIds.contains(it.item.id) &&
            it.item.fileSize != null) {
          total += it.item.fileSize!;
        }
      }
    }
    return total;
  }

  String get _formattedSelectedDeleteBytes => formatByteSize(
    _totalSelectedDeleteBytes,
    emptyLabel: '0 MB',
    gbDecimals: 1,
    mbDecimals: 0,
    kbDecimals: 0,
    includeBytesUnit: false,
  );

  void _selectAllRecommendedDelete() {
    setState(() {
      for (var i = 0; i < _groups.length; i++) {
        final g = _groups[i];
        final keepId = g.recommendedKeepId;
        final deleteIds = g.items
            .where((it) => it.item.id != keepId)
            .map((it) => it.item.id)
            .toSet();
        _groups[i] = g.copyWith(selectedDeleteIds: deleteIds);
      }
    });
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..removeCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text(
              '已智能预选所有低画质冗余版本（共 $_totalSelectedDeleteCount 项，释放 $_formattedSelectedDeleteBytes）',
            ),
          ),
        );
    }
  }

  void _clearAllDeleteSelection() {
    setState(() {
      for (var i = 0; i < _groups.length; i++) {
        _groups[i] = _groups[i].copyWith(selectedDeleteIds: const {});
      }
    });
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..removeCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 2),
            content: Text('已取消全部清理勾选'),
          ),
        );
    }
  }

  void _pruneDeletedIds(Set<String> deletedIds) {
    for (var i = 0; i < _groups.length; i++) {
      final g = _groups[i];
      final updatedItems = g.items
          .where((it) => !deletedIds.contains(it.item.id))
          .toList();
      if (updatedItems.length < 2) {
        _groups.removeAt(i);
        i--;
      } else {
        _groups[i] = DuplicateMediaGroup(
          id: g.id,
          title: g.title,
          productionYear: g.productionYear,
          matchReason: g.matchReason,
          matchDetail: g.matchDetail,
          items: updatedItems,
          recommendedKeepId: deletedIds.contains(g.recommendedKeepId)
              ? updatedItems.first.item.id
              : g.recommendedKeepId,
          selectedDeleteIds: g.selectedDeleteIds
              .where((id) => !deletedIds.contains(id))
              .toSet(),
        );
      }
    }
  }

  Future<void> _batchDeleteSelected() async {
    final count = _totalSelectedDeleteCount;
    if (count == 0) return;

    final formattedSize = _formattedSelectedDeleteBytes;

    final confirm = await peekShowDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('批量清理确认'),
        content: Text(
          '即将删除 $count 个选中的冗余媒体条目，预计释放 $formattedSize 空间。\n\n'
          '算法推荐保留的最高画质版本和未勾选条目均不会受到任何影响。\n'
          '此操作不可逆，是否立即执行？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确认清理'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final itemsToDelete = <MediaItem>[];
    for (final g in _groups) {
      for (final it in g.items) {
        if (g.selectedDeleteIds.contains(it.item.id)) {
          itemsToDelete.add(it.item);
        }
      }
    }

    var successCount = 0;
    var failCount = 0;
    final deletedIds = <String>{};

    for (final item in itemsToDelete) {
      try {
        if (item.isLocal) {
          await ref.read(localMediaLibraryProvider).deleteItem(item);
        } else if (widget.account != null) {
          final libraryService = ref.read(mediaLibraryProvider);
          await libraryService.deleteItem(widget.account!, item.id);
        }
        deletedIds.add(item.id);
        successCount++;
      } catch (error) {
        debugPrint('[dedupe] delete ${item.id} failed: $error');
        failCount++;
      }
    }

    setState(() => _pruneDeletedIds(deletedIds));

    if (mounted) {
      ScaffoldMessenger.of(context)
        ..removeCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              failCount == 0
                  ? '已成功批量清理 $successCount 项冗余版本'
                  : '批量清理完成：成功 $successCount 项，失败 $failCount 项',
            ),
          ),
        );
    }
  }

  void _toggleDeleteSelection(String groupId, String itemId) {
    setState(() {
      final index = _groups.indexWhere((g) => g.id == groupId);
      if (index == -1) return;
      final group = _groups[index];
      final nextSet = Set<String>.from(group.selectedDeleteIds);
      if (nextSet.contains(itemId)) {
        nextSet.remove(itemId);
      } else {
        nextSet.add(itemId);
      }
      _groups[index] = group.copyWith(selectedDeleteIds: nextSet);
    });
  }

  Future<void> _ignoreGroup(DuplicateMediaGroup group) async {
    final store = ref.read(duplicateIgnoredStoreProvider);
    await store.ignore(group.id);
    setState(() {
      _ignoredGroupIds = {..._ignoredGroupIds, group.id};
      _groups.removeWhere((g) => g.id == group.id);
    });
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..removeCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text('已将《${group.title}》加入查重白名单'),
          ),
        );
    }
  }

  Future<void> _deleteItem(MediaItem item) async {
    final confirm = await peekShowDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认删除该文件？'),
        content: Text(
          '即将删除媒体条目《${item.name}》。\n'
          '${item.isLocal ? '本地文件将移至系统回收站。' : '此操作将从媒体服务器中永久删除该条目及关联文件。'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      if (item.isLocal) {
        await ref.read(localMediaLibraryProvider).deleteItem(item);
      } else if (widget.account != null) {
        final libraryService = ref.read(mediaLibraryProvider);
        await libraryService.deleteItem(widget.account!, item.id);
      }

      setState(() => _pruneDeletedIds({item.id}));

      if (mounted) {
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 2),
              content: Text('已成功删除《${item.name}》'),
            ),
          );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('删除失败：$e')));
      }
    }
  }

  void _openDetail(MediaItem item) {
    if (widget.account == null) return;
    AppRoutes.openMediaDetail(context, account: widget.account, item: item);
  }

  Future<void> _openPreviewPlayback(MediaItem item) async {
    if (widget.account == null && !item.isLocal) return;
    try {
      final prepared = await ref
          .read(playbackPreparationProvider)
          .prepare(widget.account, item);
      if (!mounted) return;
      if (prepared.settings.useExternalPlayer) {
        final service = ref.read(externalPlayerServiceProvider);
        final launched = await service.launch(
          prepared.plan,
          executablePath: prepared.settings.externalPlayerPath,
          title: prepared.item.name,
        );
        if (!mounted) return;
        if (launched) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('已在外部播放器中启动《${prepared.item.name}》')),
          );
          return;
        }
      }
      await AppRoutes.openPlayback(
        context,
        account: widget.account,
        item: prepared.item,
        plan: prepared.plan,
        queue: prepared.queue,
        hardwareDecodingMode: prepared.settings.hardwareDecodingMode,
        maxStreamingBitrate: prepared.settings.maxStreamingBitrate,
        subtitlePreferences: prepared.settings.subtitlePreferences,
        enableMiniPlayer: prepared.settings.enableMiniPlayer,
        longPressSpeed: prepared.settings.longPressSpeed,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('无法开始播放：$e')));
      }
    }
  }

  List<DuplicateMediaGroup> _filteredGroups() {
    return _groups
        .where((g) {
          return switch (_selectedFilter) {
            'movie' => g.items.any((it) => it.item.kind == MediaItemKind.movie),
            'series' => g.items.any(
              (it) =>
                  it.item.kind == MediaItemKind.series ||
                  it.item.kind == MediaItemKind.episode,
            ),
            'local' => g.items.any((it) => it.item.isLocal),
            _ => true,
          };
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final filteredGroups = _filteredGroups();

    var totalSavingsBytes = 0;
    for (final g in filteredGroups) {
      totalSavingsBytes += g.potentialSavingsBytes;
    }
    final formattedSavings = formatByteSize(
      totalSavingsBytes,
      emptyLabel: '0 MB',
      gbDecimals: 1,
      mbDecimals: 0,
      kbDecimals: 0,
      includeBytesUnit: false,
    );

    final hasGlobalBackdrop = AmbientBackdropScope.hasAncestor(context);
    final bodyContent = SafeArea(
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DedupeHeaderBar(
                libraryName: widget.libraryName,
                scanning: _scanning,
                onBack: () => Navigator.of(context).pop(),
                onRescan: _initAndScan,
              ),
              DedupeMetricBar(
                scannedItemCount: _scannedItemCount,
                groupCount: filteredGroups.length,
                formattedSavings: formattedSavings,
                selectedDeleteCount: _totalSelectedDeleteCount,
                formattedSelectedDeleteBytes: _formattedSelectedDeleteBytes,
              ),
              DedupeToolbar(
                selectedFilter: _selectedFilter,
                onSelectFilter: (filter) =>
                    setState(() => _selectedFilter = filter),
                selectedDeleteCount: _totalSelectedDeleteCount,
                scanning: _scanning,
                hasGroups: _groups.isNotEmpty,
                onClearSelection: _clearAllDeleteSelection,
                onPreselectRecommended: _selectAllRecommendedDelete,
                onBatchDelete: _batchDeleteSelected,
              ),
              if (_scanWarning != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 8, 28, 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.14),
                      borderRadius: AppRadius.borderButton,
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: AppColors.error,
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _scanWarning!,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _scanning ? null : _initAndScan,
                          child: const Text('重试扫描'),
                        ),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: _scanning
                    ? Center(
                        child: Container(
                          padding: const EdgeInsets.all(32),
                          decoration: AppGlass.decoration(
                            radius: AppRadius.stage,
                          ),
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const CircularProgressIndicator(),
                              const SizedBox(height: 20),
                              Text(
                                _scanProgressMessage,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              if (_totalItemCount > 0) ...[
                                const SizedBox(height: 14),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: LinearProgressIndicator(
                                    value: (_scannedItemCount / _totalItemCount)
                                        .clamp(0.0, 1.0),
                                    minHeight: 6,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '已处理 $_scannedItemCount / $_totalItemCount 项',
                                  style: const TextStyle(
                                    fontFamily: 'Cascadia Mono',
                                    fontSize: 12,
                                    color: AppColors.textTertiary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    : filteredGroups.isEmpty
                    ? DedupeEmptyState(
                        scannedItemCount: _scannedItemCount,
                        scanning: _scanning,
                        onBack: () => Navigator.of(context).pop(),
                        onRescan: _initAndScan,
                      )
                    : ListView.separated(
                        key: const ValueKey('dedupe-groups-list'),
                        controller: _scrollController,
                        padding: EdgeInsets.fromLTRB(
                          28,
                          12,
                          28,
                          _totalSelectedDeleteCount > 0 ? 96 : 48,
                        ),
                        itemCount: filteredGroups.length,
                        separatorBuilder: (context, _) =>
                            const SizedBox(height: 24),
                        itemBuilder: (context, index) {
                          final group = filteredGroups[index];
                          return DedupeGroupCard(
                            group: group,
                            onIgnoreGroup: () => _ignoreGroup(group),
                            onOpenDetail: _openDetail,
                            onPreviewPlayback: _openPreviewPlayback,
                            onToggleDeleteSelection: (itemId) =>
                                _toggleDeleteSelection(group.id, itemId),
                            onDeleteItem: _deleteItem,
                          );
                        },
                      ),
              ),
            ],
          ),
          DedupeFloatingActionBar(
            selectedDeleteCount: _totalSelectedDeleteCount,
            formattedSelectedDeleteBytes: _formattedSelectedDeleteBytes,
            onClearSelection: _clearAllDeleteSelection,
            onBatchDelete: _batchDeleteSelected,
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: hasGlobalBackdrop
          ? Colors.transparent
          : AppColors.canvas,
      body: hasGlobalBackdrop
          ? bodyContent
          : AmbientBackdrop(child: bodyContent),
    );
  }
}
