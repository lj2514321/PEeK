import 'dart:convert';
import 'dart:io';

import 'package:embyplayer/src/core/diagnostics/app_crash_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('writes sanitized crash record and redacts credentials', () async {
    final dir = await Directory.systemTemp.createTemp('peek_crash_log_test_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    final log = AppCrashLog(directory: dir, enabled: true);
    try {
      throw StateError(
        'Request failed with Token="secret-abc" api_key=xyz123 password=hunter2',
      );
    } catch (error, stack) {
      log.recordSync(
        source: 'zone_uncaught',
        error: error,
        stackTrace: stack,
        context: 'while loading detail',
      );
    }

    expect(await log.currentFile.exists(), isTrue);
    final lines = await log.currentFile.readAsLines();
    expect(lines, hasLength(1));

    final entry = jsonDecode(lines.single) as Map<String, dynamic>;
    expect(entry['source'], 'zone_uncaught');
    expect(entry['errorType'], 'StateError');
    expect(entry['context'], 'while loading detail');
    expect(entry['error'], contains('Token=<redacted>'));
    expect(entry['error'], contains('api_key=<redacted>'));
    expect(entry['error'], contains('password=<redacted>'));
    expect(entry['error'], isNot(contains('secret-abc')));
    expect(entry['error'], isNot(contains('xyz123')));
    expect(entry['error'], isNot(contains('hunter2')));
    expect(entry['stack'], isNotEmpty);
  });

  test('rotates app_errors.log to app_errors.previous.log when full', () async {
    final dir = await Directory.systemTemp.createTemp(
      'peek_crash_log_rotate_test_',
    );
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    final log = AppCrashLog(directory: dir, maxBytes: 240, enabled: true);
    log.recordSync(source: 'flutter_error', error: StateError('first-error'));
    log.recordSync(source: 'flutter_error', error: StateError('second-error'));
    log.recordSync(source: 'flutter_error', error: StateError('third-error'));

    expect(await log.currentFile.exists(), isTrue);
    expect(await log.previousFile.exists(), isTrue);
  });
}
