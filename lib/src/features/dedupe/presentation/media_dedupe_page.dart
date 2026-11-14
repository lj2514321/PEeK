import 'dart:io';

import 'package:embyplayer/src/app/app_chrome.dart';
import 'package:embyplayer/src/app/glass.dart';
import 'package:embyplayer/src/app/theme.dart';
import 'package:embyplayer/src/core/network/network_providers.dart';
import 'package:embyplayer/src/core/presentation/peek_3d_card.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:embyplayer/src/features/dedupe/data/duplicate_detector_service.dart';
import 'package:embyplayer/src/features/dedupe/data/duplicate_ignored_store.dart';
import 'package:embyplayer/src/features/dedupe/domain/duplicate_media_group.dart';
import 'package:embyplayer/src/app/app_routes.dart';
import 'package:embyplayer/src/features/player/data/external_player_service.dart';
import 'package:embyplayer/src/features/servers/domain/media_item.dart';
import 'package:embyplayer/src/features/servers/domain/server.dart';
import 'package:flutter/foundation.dart';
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
      _scanProgressMessage = '正在读取查重白名单配置...';
    });
    final ignoredStore = ref.read(duplicateIgnoredStoreProvider);
    _ignoredGroupIds = await ignoredStore.read();

    List<MediaItem> itemsToScan = [];

    if (widget.account != null) {
      try {
        final libraryService = ref.read(mediaLibraryProvider);
        setState(() => _scanProgressMessage = '正在全面拉取媒体库所有条目及演职员元数据...');
        itemsToScan = await libraryService.fetchAllMediaForDedupe(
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
      } catch (_) {
        itemsToScan = widget.initialItems;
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

  String get _formattedSelectedDeleteBytes {
    final bytes = _totalSelectedDeleteBytes;
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
  }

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
        if (item.isLocal && item.sourcePath != null) {
          final file = File(item.sourcePath!);
          if (await file.exists()) {
            await file.delete();
          }
        } else if (widget.account != null) {
          final libraryService = ref.read(mediaLibraryProvider);
          await libraryService.deleteItem(widget.account!, item.id);
        }
        deletedIds.add(item.id);
        successCount++;
      } catch (_) {
        failCount++;
      }
    }

    setState(() {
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
    });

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
      if (item.isLocal && item.sourcePath != null) {
        final file = File(item.sourcePath!);
        if (await file.exists()) {
          await file.delete();
        }
      } else if (widget.account != null) {
        final libraryService = ref.read(mediaLibraryProvider);
        await libraryService.deleteItem(widget.account!, item.id);
      }

      setState(() {
        for (var i = 0; i < _groups.length; i++) {
          final g = _groups[i];
          final updatedItems = g.items
              .where((it) => it.item.id != item.id)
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
              recommendedKeepId: g.recommendedKeepId == item.id
                  ? updatedItems.first.item.id
                  : g.recommendedKeepId,
              selectedDeleteIds: g.selectedDeleteIds
                  .where((id) => id != item.id)
                  .toSet(),
            );
          }
        }
      });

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

  @override
  Widget build(BuildContext context) {
    final filteredGroups = _groups.where((g) {
      if (_selectedFilter == 'all') return true;
      if (_selectedFilter == 'movie') {
        return g.items.any((it) => it.item.kind == MediaItemKind.movie);
      }
      if (_selectedFilter == 'series') {
        return g.items.any(
          (it) =>
              it.item.kind == MediaItemKind.series ||
              it.item.kind == MediaItemKind.episode,
        );
      }
      if (_selectedFilter == 'local') {
        return g.items.any((it) => it.item.isLocal);
      }
      return true;
    }).toList();

    var totalSavingsBytes = 0;
    for (final g in filteredGroups) {
      totalSavingsBytes += g.potentialSavingsBytes;
    }
    final formattedSavings = totalSavingsBytes >= 1024 * 1024 * 1024
        ? '${(totalSavingsBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB'
        : '${(totalSavingsBytes / (1024 * 1024)).toStringAsFixed(0)} MB';

    final hasGlobalBackdrop = AmbientBackdropScope.hasAncestor(context);
    final bodyContent = SafeArea(
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context),
              _buildMetricBar(filteredGroups.length, formattedSavings),
              _buildToolbar(context),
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
                                    value: (_scannedItemCount /
                                            _totalItemCount)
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
                    ? _buildEmptyState()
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
                          return _buildGroupCard(group);
                        },
                      ),
              ),
            ],
          ),
          _buildFloatingActionBar(),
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

  Widget _buildHeader(BuildContext context) {
    final rightPadding = defaultTargetPlatform == TargetPlatform.windows
        ? AppChrome.windowControlsWidth + 18.0
        : 28.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(28, 16, rightPadding, 12),
      child: Row(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: AppRadius.borderCapsule,
              hoverColor: Colors.white.withValues(alpha: 0.12),
              onTap: () => Navigator.of(context).pop(),
              child: Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.18),
                    width: 1.0,
                  ),
                ),
                child: const Icon(
                  Icons.arrow_back_rounded,
                  size: 20,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.spotlight.withValues(alpha: 0.14),
                        borderRadius: AppRadius.borderButton,
                        border: Border.all(
                          color: AppColors.spotlight.withValues(alpha: 0.32),
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_fix_high_rounded,
                            size: 11,
                            color: AppColors.spotlight,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            widget.libraryName != null
                                ? '媒体库 · ${widget.libraryName}'
                                : '智能存储优化',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                              color: AppColors.spotlight,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  widget.libraryName != null
                      ? '媒体库查重与智能去重 · ${widget.libraryName}'
                      : '媒体库查重与智能去重',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  '基于 TMDb 元数据、封面海报、同名演职员、片长及识别码，多维聚类识别冗余文件',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          FilledButton.icon(
            onPressed: _scanning ? null : _initAndScan,
            icon: _scanning
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('重新扫描'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.12),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: AppRadius.shapeButton,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricBar(int groupCount, String formattedSavings) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 960;
        final card1 = _buildMetricCard(
          title: '已扫描条目',
          value: '$_scannedItemCount 项',
          icon: Icons.movie_filter_rounded,
          color: AppColors.indigo,
        );
        final card2 = _buildMetricCard(
          title: '发现重复组',
          value: '$groupCount 组',
          icon: Icons.difference_rounded,
          color: AppColors.spotlight,
          isHighlighted: groupCount > 0,
        );
        final card3 = _buildMetricCard(
          title: '预估可释放空间',
          value: formattedSavings,
          icon: Icons.cleaning_services_rounded,
          color: AppColors.success,
        );
        final card4 = _buildMetricCard(
          title: '已选待清理',
          value:
              '$_totalSelectedDeleteCount 项 · $_formattedSelectedDeleteBytes',
          icon: Icons.delete_sweep_rounded,
          color: _totalSelectedDeleteCount > 0
              ? AppColors.error
              : AppColors.textTertiary,
          isHighlighted: _totalSelectedDeleteCount > 0,
        );

        if (isCompact) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(28, 4, 28, 14),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: card1),
                    const SizedBox(width: 14),
                    Expanded(child: card2),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: card3),
                    const SizedBox(width: 14),
                    Expanded(child: card4),
                  ],
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(28, 4, 28, 14),
          child: Row(
            children: [
              Expanded(child: card1),
              const SizedBox(width: 14),
              Expanded(child: card2),
              const SizedBox(width: 14),
              Expanded(child: card3),
              const SizedBox(width: 14),
              Expanded(child: card4),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    bool isHighlighted = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isHighlighted ? 0.12 : 0.08),
        borderRadius: AppRadius.borderCard,
        border: Border.all(
          color: color.withValues(alpha: isHighlighted ? 0.48 : 0.22),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
          if (isHighlighted)
            BoxShadow(
              color: color.withValues(alpha: 0.18),
              blurRadius: 20,
              spreadRadius: 1,
            ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: AppRadius.borderInput,
              border: Border.all(
                color: color.withValues(alpha: 0.35),
                width: 1.0,
              ),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                    color: AppColors.textTertiary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cascadia Mono',
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 860;

        final filterSegment = Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: AppRadius.borderInput,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.12),
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _filterChip('all', '全部类型', Icons.apps_rounded),
              const SizedBox(width: 4),
              _filterChip('movie', '电影', Icons.movie_rounded),
              const SizedBox(width: 4),
              _filterChip('series', '剧集/单集', Icons.tv_rounded),
              const SizedBox(width: 4),
              _filterChip('local', '本地文件', Icons.folder_open_rounded),
            ],
          ),
        );

        final actionButtons = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_totalSelectedDeleteCount > 0) ...[
              TextButton.icon(
                onPressed: _clearAllDeleteSelection,
                icon: const Icon(Icons.close_rounded, size: 14),
                label: Text('取消全选 ($_totalSelectedDeleteCount)'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
            ],
            OutlinedButton.icon(
              key: const ValueKey('dedupe-smart-preselect-btn'),
              onPressed: _scanning || _groups.isEmpty
                  ? null
                  : _selectAllRecommendedDelete,
              icon: const Icon(Icons.auto_awesome_rounded, size: 16),
              label: const Text('一键预选冗余'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                side: BorderSide(
                  color: Colors.white.withValues(alpha: 0.24),
                  width: 1.0,
                ),
                shape: AppRadius.shapeButton,
              ),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              key: const ValueKey('dedupe-batch-delete-btn'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                shape: AppRadius.shapeButton,
              ),
              onPressed: _scanning || _totalSelectedDeleteCount == 0
                  ? null
                  : _batchDeleteSelected,
              icon: const Icon(Icons.delete_sweep_rounded, size: 16),
              label: Text('批量清理 ($_totalSelectedDeleteCount 项)'),
            ),
          ],
        );

        if (isNarrow) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: filterSegment,
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: actionButtons,
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 14),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: filterSegment,
                ),
              ),
              const SizedBox(width: 16),
              actionButtons,
            ],
          ),
        );
      },
    );
  }

  Widget _filterChip(String key, String label, [IconData? icon]) {
    final selected = _selectedFilter == key;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: AppRadius.borderButton,
        onTap: () => setState(() => _selectedFilter = key),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.spotlight.withValues(alpha: 0.22)
                : Colors.transparent,
            borderRadius: AppRadius.borderButton,
            border: Border.all(
              color: selected
                  ? AppColors.spotlight.withValues(alpha: 0.44)
                  : Colors.transparent,
              width: 1.0,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppColors.spotlight.withValues(alpha: 0.20),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: selected
                      ? AppColors.spotlight
                      : AppColors.textTertiary,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? Colors.white : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGroupCard(DuplicateMediaGroup group) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppGlass.decoration(radius: AppRadius.card, elevated: true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.spotlight.withValues(alpha: 0.16),
                  borderRadius: AppRadius.borderButton,
                ),
                child: const Icon(
                  Icons.copy_all_rounded,
                  size: 18,
                  color: AppColors.spotlight,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  group.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (group.productionYear != null) ...[
                const SizedBox(width: 6),
                Text(
                  '(${group.productionYear})',
                  style: const TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 14,
                  ),
                ),
              ],
              const SizedBox(width: 12),
              VisionGlassBadge(
                label: group.matchDetail,
                icon: Icons.verified_rounded,
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _ignoreGroup(group),
                icon: const Icon(Icons.remove_circle_outline_rounded, size: 15),
                label: const Text('忽略此组', style: TextStyle(fontSize: 12.5)),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
          const SizedBox(height: 16),
          // Adaptive items comparison grid
          LayoutBuilder(
            builder: (context, cardConstraints) {
              final width = cardConstraints.maxWidth;
              final int columns = width >= 1280 ? 3 : (width >= 740 ? 2 : 1);
              final double spacing = 16.0;
              final double itemWidth =
                  (width - (columns - 1) * spacing) / columns;

              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final groupItem in group.items)
                    SizedBox(
                      width: itemWidth,
                      child: _buildItemComparisonCard(group, groupItem),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildItemComparisonCard(
    DuplicateMediaGroup group,
    DuplicateGroupItem groupItem,
  ) {
    final item = groupItem.item;
    final metrics = groupItem.metrics;
    final isKeep = groupItem.isRecommendedKeep;
    final isSelectedDelete = group.selectedDeleteIds.contains(item.id);

    final bestGroupItem = group.items.firstWhere(
      (it) => it.isRecommendedKeep,
      orElse: () => group.items.first,
    );
    final scoreDiff = bestGroupItem.metrics.qualityScore - metrics.qualityScore;

    final borderColor = isKeep
        ? AppColors.success.withValues(alpha: 0.45)
        : (isSelectedDelete
            ? AppColors.error.withValues(alpha: 0.50)
            : Colors.white.withValues(alpha: 0.12));

    final bgColor = isKeep
        ? AppColors.success.withValues(alpha: 0.08)
        : (isSelectedDelete
            ? AppColors.error.withValues(alpha: 0.08)
            : Colors.white.withValues(alpha: 0.04));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: AppRadius.borderCard,
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: [
          if (isSelectedDelete)
            BoxShadow(
              color: AppColors.error.withValues(alpha: 0.16),
              blurRadius: 16,
            )
          else if (isKeep)
            BoxShadow(
              color: AppColors.success.withValues(alpha: 0.12),
              blurRadius: 16,
            ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Poster
          SizedBox(
            width: 76,
            height: 114,
            child: Peek3DCard(
              onTap: () => _openDetail(item),
              child: ClipRRect(
                borderRadius: AppRadius.borderButton,
                child: PeekMediaImage(
                  uri: item.imageUri,
                  headers: item.imageHeaders,
                  kind: PeekMediaImageKind.poster,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          // Details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (isKeep)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: const BoxDecoration(
                          color: AppColors.success,
                          borderRadius: AppRadius.borderButton,
                        ),
                        child: const Text(
                          '推荐保留 (优质)',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.black,
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.error.withValues(alpha: 0.18),
                          borderRadius: AppRadius.borderButton,
                          border: Border.all(
                            color: AppColors.error.withValues(alpha: 0.4),
                            width: 0.8,
                          ),
                        ),
                        child: const Text(
                          '冗余拷贝',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AppColors.error,
                          ),
                        ),
                      ),
                    const Spacer(),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '综合评分: ${metrics.qualityScore}',
                          style: const TextStyle(
                            fontFamily: 'Cascadia Mono',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if (!isKeep && scoreDiff > 0)
                          Text(
                            '比保留版本低 $scoreDiff 分',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.orangeAccent,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    VisionGlassBadge(
                      label: metrics.resolutionLabel,
                      icon: Icons.hd_rounded,
                    ),
                    VisionGlassBadge(
                      label: metrics.videoCodec,
                      icon: Icons.video_file_rounded,
                    ),
                    VisionGlassBadge(
                      label: metrics.formattedFileSize,
                      icon: Icons.storage_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (metrics.advantageTags.isNotEmpty)
                  Text(
                    '亮点: ${metrics.advantageTags.join(" · ")}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                const SizedBox(height: 10),
                // Actions
                Row(
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        minimumSize: const Size(0, 30),
                        shape: AppRadius.shapeButton,
                      ),
                      onPressed: () => _openPreviewPlayback(item),
                      icon: const Icon(Icons.play_arrow_rounded, size: 15),
                      label: const Text('试播对比', style: TextStyle(fontSize: 11)),
                    ),
                    const Spacer(),
                    if (!isKeep) ...[
                      InkWell(
                        borderRadius: AppRadius.borderButton,
                        onTap: () => _toggleDeleteSelection(group.id, item.id),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Checkbox(
                              value: isSelectedDelete,
                              activeColor: AppColors.error,
                              onChanged: (_) =>
                                  _toggleDeleteSelection(group.id, item.id),
                            ),
                            const Text('标记', style: TextStyle(fontSize: 11)),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.error.withValues(
                            alpha: 0.85,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          minimumSize: const Size(0, 30),
                          shape: AppRadius.shapeButton,
                        ),
                        onPressed: () => _deleteItem(item),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 13,
                        ),
                        label: const Text(
                          '清理删除',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingActionBar() {
    final hasSelection = _totalSelectedDeleteCount > 0;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 24,
      child: Center(
        child: AnimatedSwitcher(
          duration: AppMotion.standard,
          reverseDuration: AppMotion.fast,
          switchInCurve: AppMotion.enterCurve,
          switchOutCurve: AppMotion.exitCurve,
          transitionBuilder: (child, animation) {
            return SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.0, 1.4),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: animation,
                curve: AppMotion.enterCurve,
                reverseCurve: AppMotion.exitCurve,
              )),
              child: FadeTransition(
                opacity: CurvedAnimation(
                  parent: animation,
                  curve: AppMotion.enterCurve,
                  reverseCurve: AppMotion.exitCurve,
                ),
                child: child,
              ),
            );
          },
          child: hasSelection
              ? KeyedSubtree(
                  key: const ValueKey('dedupe-floating-island-container'),
                  child: VisionGlassCapsuleIsland(
                    margin: EdgeInsets.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppColors.error.withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.delete_sweep_rounded,
                            color: AppColors.error,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text.rich(
                          TextSpan(
                            text: '已选 ',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                            children: [
                              TextSpan(
                                text: '$_totalSelectedDeleteCount',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  fontFamily: 'Cascadia Mono',
                                ),
                              ),
                              const TextSpan(text: ' 项 · 预计释放 '),
                              TextSpan(
                                text: _formattedSelectedDeleteBytes,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.success,
                                  fontFamily: 'Cascadia Mono',
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        TextButton(
                          onPressed: _clearAllDeleteSelection,
                          child: const Text('取消全选'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          key: const ValueKey(
                            'dedupe-floating-batch-delete-btn',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.error,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            shape: AppRadius.shapeButton,
                          ),
                          onPressed: _batchDeleteSelected,
                          icon: const Icon(
                            Icons.delete_sweep_rounded,
                            size: 16,
                          ),
                          label: const Text('立即批量清理'),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox.shrink(
                  key: ValueKey('dedupe-floating-island-idle'),
                ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
          padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 32),
          constraints: const BoxConstraints(maxWidth: 520),
          decoration: AppGlass.visionOSDecoration(
            radius: AppRadius.stage,
            elevated: true,
            glowColor: AppColors.success.withValues(alpha: 0.12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.success.withValues(alpha: 0.14),
                  border: Border.all(
                    color: AppColors.success.withValues(alpha: 0.36),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.verified_rounded,
                  color: AppColors.success,
                  size: 44,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                '太棒了！媒体库未发现任何冗余重复内容',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _scannedItemCount > 0
                    ? '已对 $_scannedItemCount 个媒体文件执行多维特征识别（比对 TMDb 元数据、封面指纹、演职员与规格特征），当前分类下未检测到冗余拷贝。'
                    : '当前分类下没有相同 TMDb ID 或同名上映年份的重复媒体。',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: AppColors.textTertiary,
                ),
              ),
              const SizedBox(height: 22),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded, size: 16),
                    label: const Text('返回媒体库'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.22),
                        width: 1.0,
                      ),
                      shape: AppRadius.shapeButton,
                    ),
                  ),
                  const SizedBox(width: 14),
                  FilledButton.icon(
                    onPressed: _scanning ? null : _initAndScan,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('重新检测'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      shape: AppRadius.shapeButton,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
