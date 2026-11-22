import 'dart:io';

import 'package:embyplayer/src/features/analytics/data/viewing_history_store.dart';
import 'package:embyplayer/src/features/danmaku/data/dandanplay_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('DanmakuItem parses DandanPlay JSON comment correctly', () {
    final json = {'p': '12.5,1,16777215,user1', 'm': '这是一条弹幕测试'};
    final item = DanmakuItem.fromDandanJson(json);
    expect(item.timeSeconds, 12.5);
    expect(item.type, 1);
    expect(item.color, 16777215);
    expect(item.text, '这是一条弹幕测试');
  });

  test('ViewingHistoryStore records viewing history correctly', () async {
    final directory = await Directory.systemTemp.createTemp(
      'peek_viewing_history_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final store = ViewingHistoryStore(directory: directory);

    expect(await store.readRecords(), isEmpty);

    await store.recordViewing(minutes: 45, kind: 'movie');
    final records = await store.readRecords();
    expect(records, hasLength(1));
    expect(records.single.minutes, 45);
    expect(records.single.kind, 'movie');
  });

  test('ViewingHistoryStore never seeds invented data', () async {
    final directory = await Directory.systemTemp.createTemp(
      'peek_viewing_history_',
    );
    addTearDown(() => directory.delete(recursive: true));
    await File(
      '${directory.path}${Platform.pathSeparator}viewing_history_v1.json',
    ).writeAsString('{not json');

    final store = ViewingHistoryStore(directory: directory);

    expect(await store.readRecords(), isEmpty);
  });
}
