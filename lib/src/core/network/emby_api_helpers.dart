import 'package:embyplayer/src/core/domain/server.dart';

/// Shared URL, header, and safe JSON reading utilities for Jellyfin/Emby API clients.
abstract final class EmbyApiHelpers {
  static const clientName = 'PEeK';
  static const deviceName = 'Windows';
  static const clientVersion = '0.1.0';

  /// Joins [path] onto [base] without duplicating empty path segments.
  static Uri appendPath(Uri base, String path) {
    final baseSegments = base.pathSegments.where((s) => s.isNotEmpty);
    final additionalSegments = path.split('/').where((s) => s.isNotEmpty);
    return base.replace(pathSegments: [...baseSegments, ...additionalSegments]);
  }

  /// Builds the `Authorization` / `X-Emby-Authorization` value for login or playback.
  static String authorizationHeaderValue(
    ServerKind kind,
    String deviceId, {
    String? token,
  }) {
    final scheme = kind == ServerKind.emby ? 'Emby' : 'MediaBrowser';
    final buffer = StringBuffer(
      '$scheme Client="$clientName", Device="$deviceName", '
      'DeviceId="$deviceId", Version="$clientVersion"',
    );
    if (token != null && token.isNotEmpty) {
      buffer.write(', Token="$token"');
    }
    return buffer.toString();
  }

  /// Builds standard authenticated headers expected by Jellyfin and Emby servers.
  static Map<String, String> authenticatedHeaders(AuthenticatedServer account) {
    final token = account.accessToken;
    final deviceId = account.deviceId;
    final authValue = deviceId.isNotEmpty
        ? authorizationHeaderValue(account.server.kind, deviceId, token: token)
        : 'MediaBrowser Token="$token"';
    return {
      'Authorization': authValue,
      'X-Emby-Token': token,
      'X-MediaBrowser-Token': token,
    };
  }

  /// Reads a non-empty [String] from [data] at [key], or returns [fallback].
  static String readString(
    Map<String, dynamic>? data,
    String key, {
    String fallback = '',
  }) {
    final value = data?[key];
    return value is String && value.isNotEmpty ? value : fallback;
  }

  /// Reads a non-empty [String] from [data] at [key], or returns `null`.
  static String? readNullableString(Map<String, dynamic>? data, String key) {
    final value = data?[key];
    return value is String && value.isNotEmpty ? value : null;
  }

  /// Reads a numeric [value] as `int`, or returns `null`.
  static int? readInt(Object? value) => value is num ? value.toInt() : null;
}
