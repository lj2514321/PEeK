import 'dart:convert';
import 'dart:io';

import 'package:embyplayer/src/core/storage/app_storage_path.dart';
import 'package:flutter/foundation.dart';

/// Writes sanitized unhandled Flutter, platform-dispatcher, and zone errors to
/// `app_errors.log` synchronously with bounded rotation so crashes leave data.
class AppCrashLog {
  AppCrashLog({
    this.directory,
    this.maxBytes = 512 * 1024,
    DateTime Function()? now,
    this.enabled,
  }) : _now = now ?? DateTime.now;

  static final AppCrashLog instance = AppCrashLog();

  final Directory? directory;
  final int maxBytes;
  final DateTime Function() _now;
  final bool? enabled;

  String _windowRole = 'unknown';
  bool _handlersInstalled = false;
  FlutterExceptionHandler? _previousFlutterErrorHandler;
  bool Function(Object error, StackTrace stack)? _previousPlatformErrorHandler;

  static const int _maxErrorLength = 800;
  static const int _maxStackLength = 2400;

  static final _sensitiveCredentialPattern = RegExp(
    r'\b(api[_-]?key|access[_-]?token|token|authorization|password|pw)\b\s*[:=]\s*[^,\s;]+',
    caseSensitive: false,
  );
  static final _authHeaderTokenPattern = RegExp(
    r'Token="[^"]*"',
    caseSensitive: false,
  );
  static final _urlQuerySecretPattern = RegExp(
    r'([?&])(api[_-]?key|access[_-]?token|token)=[^&\s]+',
    caseSensitive: false,
  );

  bool get _isEnabled =>
      enabled ??
      (directory != null ||
          AppStoragePath.overrideDirectory != null ||
          !Platform.environment.containsKey('FLUTTER_TEST'));

  Directory? get _resolvedDirectory {
    if (directory != null) return directory;
    try {
      return AppStoragePath.logsDirectory;
    } catch (_) {
      return null;
    }
  }

  File get currentFile => File(
    '${(_resolvedDirectory ?? AppStoragePath.logsDirectory).path}'
    '${Platform.pathSeparator}app_errors.log',
  );

  File get previousFile => File(
    '${(_resolvedDirectory ?? AppStoragePath.logsDirectory).path}'
    '${Platform.pathSeparator}app_errors.previous.log',
  );

  /// Updates the active window role included in subsequent error entries.
  void setWindowRole(String windowRole) {
    _windowRole = windowRole;
  }

  /// Registers global [FlutterError.onError] and [PlatformDispatcher.onError]
  /// hooks once per isolate, chaining any previously registered handlers.
  void installGlobalHandlers({required String windowRole}) {
    _windowRole = windowRole;
    if (_handlersInstalled) return;
    _handlersInstalled = true;

    _previousFlutterErrorHandler = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      recordSync(
        source: 'flutter_error',
        error: details.exception,
        stackTrace: details.stack,
        context: details.context?.toDescription(),
      );
      final previous = _previousFlutterErrorHandler;
      if (previous != null) {
        previous(details);
      } else {
        FlutterError.presentError(details);
      }
    };

    _previousPlatformErrorHandler = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      recordSync(
        source: 'platform_dispatcher',
        error: error,
        stackTrace: stack,
      );
      final previous = _previousPlatformErrorHandler;
      if (previous != null) {
        return previous(error, stack);
      }
      return true;
    };
  }

  /// Synchronously appends a sanitized error record without throwing.
  void recordSync({
    required String source,
    required Object error,
    StackTrace? stackTrace,
    String? context,
  }) {
    if (!_isEnabled) return;
    final dir = _resolvedDirectory;
    if (dir == null) return;

    final record = <String, Object?>{
      'timestamp': _now().toUtc().toIso8601String(),
      'pid': pid,
      'window': _windowRole,
      'source': source,
      'errorType': error.runtimeType.toString(),
      'error': sanitizeText('$error', maxLength: _maxErrorLength),
      if (context != null && context.trim().isNotEmpty)
        'context': sanitizeText(context, maxLength: 240),
      if (stackTrace != null)
        'stack': sanitizeText(
          '$stackTrace',
          maxLength: _maxStackLength,
          collapseWhitespace: false,
        ),
    };
    final line = '${jsonEncode(record)}\n';

    try {
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      final file = File('${dir.path}${Platform.pathSeparator}app_errors.log');
      final prev = File(
        '${dir.path}${Platform.pathSeparator}app_errors.previous.log',
      );
      final incomingBytes = utf8.encode(line).length;
      if (file.existsSync() && file.lengthSync() + incomingBytes > maxBytes) {
        if (prev.existsSync()) prev.deleteSync();
        file.renameSync(prev.path);
      }
      file.writeAsStringSync(line, mode: FileMode.append, flush: true);
    } on FileSystemException {
      // Error logging must never cascade inside an error handler.
    } catch (_) {
      // Never propagate unexpected IO errors from crash logging.
    }
  }

  /// Redacts credential substrings and truncates [rawText] safely.
  static String sanitizeText(
    String rawText, {
    int maxLength = _maxErrorLength,
    bool collapseWhitespace = true,
  }) {
    var result = rawText.replaceAll(
      _authHeaderTokenPattern,
      'Token="<redacted>"',
    );
    result = result.replaceAllMapped(
      _urlQuerySecretPattern,
      (match) => '${match.group(1)}${match.group(2)}=<redacted>',
    );
    result = result.replaceAllMapped(
      _sensitiveCredentialPattern,
      (match) => '${match.group(1)}=<redacted>',
    );
    if (collapseWhitespace) {
      result = result.replaceAll(RegExp(r'\s+'), ' ').trim();
    } else {
      result = result.trim();
    }
    if (result.length > maxLength) {
      return '${result.substring(0, maxLength)}...';
    }
    return result;
  }
}
