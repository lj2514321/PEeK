import 'dart:convert';
import 'dart:io';

import 'package:embyplayer/src/core/storage/app_storage_path.dart';

/// Writes sanitized HTTP transport and 5xx diagnostic records to
/// `network_diagnostics.log` with bounded rotation.
class NetworkDiagnosticLog {
  NetworkDiagnosticLog({
    this.directory,
    this.maxBytes = 512 * 1024,
    DateTime Function()? now,
    this.enabled,
  }) : _now = now ?? DateTime.now;

  final Directory? directory;
  final int maxBytes;
  final DateTime Function() _now;
  final bool? enabled;
  Future<void> _writeQueue = Future.value();

  static const int _maxDetailLength = 240;

  static final _sensitiveCredentialPattern = RegExp(
    r'\b(api[_-]?key|access[_-]?token|token|authorization|password|pw)\b\s*[:=]\s*[^,\s;]+',
    caseSensitive: false,
  );
  static final _authHeaderTokenPattern = RegExp(
    r'Token="[^"]*"',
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
    '${(_resolvedDirectory ?? AppStoragePath.logsDirectory).path}${Platform.pathSeparator}network_diagnostics.log',
  );

  File get previousFile => File(
    '${(_resolvedDirectory ?? AppStoragePath.logsDirectory).path}${Platform.pathSeparator}network_diagnostics.previous.log',
  );

  /// Records a sanitized network error entry asynchronously without throwing.
  Future<void> writeError({
    required String method,
    required Uri uri,
    required String errorType,
    int? statusCode,
    int? elapsedMs,
    int retryAttempts = 0,
    bool isBackground = false,
    String? detail,
  }) {
    if (!_isEnabled) return Future.value();
    final record = <String, Object?>{
      'timestamp': _now().toUtc().toIso8601String(),
      'method': method.toUpperCase(),
      'target': sanitizeUri(uri),
      'errorType': errorType,
      'statusCode': ?statusCode,
      'elapsedMs': ?elapsedMs,
      'retryAttempts': retryAttempts,
      'isBackground': isBackground,
      if (detail != null && detail.trim().isNotEmpty)
        'detail': sanitizeDetail(detail),
    };
    final line = '${jsonEncode(record)}\n';
    _writeQueue = _writeQueue.catchError((_) {}).then((_) => _append(line));
    return _writeQueue;
  }

  /// Strips query parameter values and userInfo from [uri], preserving only
  /// scheme, host, port, path, and query parameter names.
  static String sanitizeUri(Uri uri) {
    final buffer = StringBuffer();
    if (uri.scheme.isNotEmpty) {
      buffer
        ..write(uri.scheme)
        ..write('://');
    }
    if (uri.host.isNotEmpty) {
      buffer.write(uri.host);
      if (uri.hasPort) {
        buffer
          ..write(':')
          ..write(uri.port);
      }
    }
    buffer.write(uri.path.isEmpty ? '/' : uri.path);
    if (uri.queryParametersAll.isNotEmpty) {
      final keys = uri.queryParametersAll.keys.toList(growable: false)..sort();
      buffer
        ..write('?keys=')
        ..write(keys.join(','));
    }
    return buffer.toString();
  }

  /// Redacts credential substrings and truncates [rawDetail] to [_maxDetailLength].
  static String sanitizeDetail(String rawDetail) {
    var result = rawDetail.replaceAll(
      _authHeaderTokenPattern,
      'Token="<redacted>"',
    );
    result = result.replaceAllMapped(
      _sensitiveCredentialPattern,
      (match) => '${match.group(1)}=<redacted>',
    );
    result = result.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (result.length > _maxDetailLength) {
      return '${result.substring(0, _maxDetailLength)}...';
    }
    return result;
  }

  Future<void> _append(String line) async {
    final dir = _resolvedDirectory;
    if (dir == null) return;
    try {
      await dir.create(recursive: true);
      final file = File(
        '${dir.path}${Platform.pathSeparator}network_diagnostics.log',
      );
      final prev = File(
        '${dir.path}${Platform.pathSeparator}network_diagnostics.previous.log',
      );
      final incomingBytes = utf8.encode(line).length;
      if (await file.exists() &&
          await file.length() + incomingBytes > maxBytes) {
        if (await prev.exists()) await prev.delete();
        await file.rename(prev.path);
      }
      await file.writeAsString(line, mode: FileMode.append, flush: true);
    } on FileSystemException {
      // Diagnostics must never interrupt app traffic.
    } catch (_) {
      // Never propagate unexpected IO errors from diagnostic logging.
    }
  }
}
