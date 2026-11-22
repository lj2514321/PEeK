import 'package:dio/dio.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/network/emby_api_helpers.dart';
import 'package:embyplayer/src/features/auth/domain/quick_connect.dart';
import 'package:flutter/foundation.dart';

/// Handles Quick Connect initiation and polling over HTTP.
class QuickConnectService implements QuickConnectClient {
  QuickConnectService(this._dio);

  final Dio _dio;

  static final String _authHeader = EmbyApiHelpers.authorizationHeaderValue(
    ServerKind.jellyfin,
    'quickconnect-client',
  );

  static final Map<String, String> _headers = {
    'Authorization': _authHeader,
    'X-Emby-Authorization': _authHeader,
  };

  @override
  Future<QuickConnectInitResult?> initiateQuickConnect(Uri serverUri) async {
    final uri = EmbyApiHelpers.appendPath(serverUri, 'QuickConnect/Initiate');
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        uri.toString(),
        options: Options(headers: _headers),
      );
      if (response.data is Map<String, dynamic>) {
        return QuickConnectInitResult.fromJson(response.data!);
      }
      return null;
    } catch (error) {
      debugPrint('[quick_connect] initiate failed: $error');
      return null;
    }
  }

  @override
  Future<QuickConnectStateResult?> checkQuickConnectState(
    Uri serverUri,
    String secret,
  ) async {
    final uri = EmbyApiHelpers.appendPath(serverUri, 'QuickConnect/Connect');
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        uri.toString(),
        queryParameters: {'secret': secret},
        options: Options(headers: _headers),
      );
      if (response.data is Map<String, dynamic>) {
        return QuickConnectStateResult.fromJson(response.data!);
      }
      return null;
    } catch (error) {
      debugPrint('[quick_connect] poll failed: $error');
      return null;
    }
  }
}
