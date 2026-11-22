import 'dart:convert';
import 'dart:io';

import 'package:embyplayer/src/core/storage/app_storage_path.dart';
import 'package:flutter/foundation.dart';

class ViewingRecord {
  const ViewingRecord({
    required this.dateString,
    required this.minutes,
    required this.kind, // 'movie' or 'series'
  });

  factory ViewingRecord.fromJson(Map<String, dynamic> json) {
    return ViewingRecord(
      dateString: json['dateString'] as String? ?? '',
      minutes: json['minutes'] as int? ?? 0,
      kind: json['kind'] as String? ?? 'movie',
    );
  }

  final String dateString;
  final int minutes;
  final String kind;

  Map<String, dynamic> toJson() => {
    'dateString': dateString,
    'minutes': minutes,
    'kind': kind,
  };
}

class ViewingHistoryStore {
  ViewingHistoryStore({Directory? directory})
    : _directory = directory ?? _defaultDirectory();

  final Directory _directory;

  File get _file => File(
    '${_directory.path}${Platform.pathSeparator}viewing_history_v1.json',
  );

  static Directory _defaultDirectory() => AppStoragePath.defaultDirectory;

  Future<List<ViewingRecord>> readRecords() async {
    try {
      final file = _file;
      if (!await file.exists()) return const [];
      final content = await file.readAsString();
      final list = jsonDecode(content);
      if (list is List) {
        return list
            .whereType<Map<String, dynamic>>()
            .map(ViewingRecord.fromJson)
            .toList(growable: false);
      }
    } catch (error) {
      // Never substitute made-up data: it would be written back to disk with
      // the first real record and shown as the user's own history.
      debugPrint('[viewing_history] read failed: $error');
    }
    return const [];
  }

  Future<void> recordViewing({
    required int minutes,
    required String kind,
  }) async {
    try {
      final records = (await readRecords()).toList();
      final now = DateTime.now();
      final dateStr =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      records.add(
        ViewingRecord(dateString: dateStr, minutes: minutes, kind: kind),
      );
      if (!await _directory.exists()) {
        await _directory.create(recursive: true);
      }
      await _file.writeAsString(
        jsonEncode(records.map((e) => e.toJson()).toList()),
      );
    } catch (error) {
      debugPrint('[viewing_history] write failed: $error');
    }
  }
}
