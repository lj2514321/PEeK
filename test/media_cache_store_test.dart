import 'dart:io';

import 'package:embyplayer/src/core/storage/media_cache_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('persists media metadata across cache store instances', () async {
    final directory = await Directory.systemTemp.createTemp(
      'projection_booth_cache_test_',
    );
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });

    final first = JsonFileMediaCacheStore(directory: directory);
    await first.write('library-key', {
      'Items': [
        {'Id': 'movie-id', 'Name': '示例电影'},
      ],
    });

    final second = JsonFileMediaCacheStore(directory: directory);
    final cached = await second.read(
      'library-key',
      maxAge: const Duration(hours: 1),
    );

    expect(cached, isNotNull);
    expect((cached!.payload['Items'] as List).single['Name'], '示例电影');
  });

  test('honors cache freshness without deleting stale fallback data', () async {
    var now = DateTime.utc(2026, 7, 18, 12);
    final cache = MemoryMediaCacheStore(clock: () => now);
    await cache.write('key', {'value': 1});

    now = now.add(const Duration(minutes: 11));

    expect(
      await cache.read('key', maxAge: const Duration(minutes: 10)),
      isNull,
    );
    expect((await cache.read('key'))?.payload['value'], 1);
  });

  test(
    'coalesces rapid debounced writes while serving immediate reads from memory',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'projection_booth_cache_debounce_test_',
      );
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });

      final store = JsonFileMediaCacheStore(
        directory: directory,
        persistDebounce: const Duration(milliseconds: 80),
      );
      addTearDown(store.dispose);

      for (var i = 0; i < 4; i++) {
        await store.write('item-$i', {'id': 'm-$i'});
      }

      // Immediate reads succeed from memory even before debounced flush.
      for (var i = 0; i < 4; i++) {
        expect((await store.read('item-$i'))?.payload['id'], 'm-$i');
      }

      await store.flush();

      final reopened = JsonFileMediaCacheStore(directory: directory);
      for (var i = 0; i < 4; i++) {
        expect((await reopened.read('item-$i'))?.payload['id'], 'm-$i');
      }
    },
  );

  test(
    'defaults to 400 entries and decodes large payloads cleanly via Isolate',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'projection_booth_cache_isolate_test_',
      );
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });

      final store = JsonFileMediaCacheStore(directory: directory);
      expect(store.maxEntries, 400);

      final bigItems = [
        for (var i = 0; i < 200; i++)
          {'Id': 'item-$i', 'Name': '长片测试条目名称-$i', 'Overview': 'x' * 80},
      ];
      await store.write('big-page', {'Items': bigItems});

      final reopened = JsonFileMediaCacheStore(directory: directory);
      final entry = await reopened.read('big-page');
      expect(entry, isNotNull);
      expect((entry!.payload['Items'] as List).length, 200);
    },
  );
}
