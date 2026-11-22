import 'dart:convert';
import 'dart:io';

import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/storage/app_storage_path.dart';
import 'package:embyplayer/src/core/storage/secure_token_store.dart';
import 'package:embyplayer/src/features/scrobble/domain/bangumi_profile.dart';
import 'package:flutter/foundation.dart';

class BangumiStore {
  BangumiStore({Directory? directory, SecureTokenStore? tokenStore})
    : _directory = directory ?? AppStoragePath.defaultDirectory,
      _isDefaultDirectory = directory == null,
      _tokenStore =
          tokenStore ?? (directory == null ? SecureTokenStore() : null);

  final Directory _directory;
  final bool _isDefaultDirectory;
  final SecureTokenStore? _tokenStore;

  static const _tokenSecretKey = 'bangumi_access_token_v1';
  static bool _hasCachedDefaultProfile = false;
  static BangumiProfile? _cachedDefaultProfile;

  bool get hasMemoryCachedProfile =>
      !AppMotion.isTest && _isDefaultDirectory && _hasCachedDefaultProfile;

  BangumiProfile? get memoryCachedProfile => _cachedDefaultProfile;

  static Future<void> prewarm() async {
    if (AppMotion.isTest || _hasCachedDefaultProfile) return;
    await BangumiStore().readProfile();
  }

  File get _file => File(
    '${_directory.path}${Platform.pathSeparator}bangumi_profile_v1.json',
  );

  Future<BangumiProfile?> readProfile() async {
    if (!AppMotion.isTest && _isDefaultDirectory && _hasCachedDefaultProfile) {
      return _cachedDefaultProfile;
    }
    try {
      final file = _file;
      if (!await file.exists()) {
        if (!AppMotion.isTest && _isDefaultDirectory) {
          _cachedDefaultProfile = null;
          _hasCachedDefaultProfile = true;
        }
        return null;
      }
      final content = await file.readAsString();
      final map = jsonDecode(content);
      if (map is Map<String, dynamic>) {
        var profile = BangumiProfile.fromJson(map);
        final tokenStore = _tokenStore;
        if (tokenStore != null) {
          final storedToken = await tokenStore.readSecret(_tokenSecretKey);
          if (storedToken != null && storedToken.isNotEmpty) {
            profile = profile.copyWith(accessToken: storedToken);
          } else if (profile.accessToken.isNotEmpty) {
            // Migrate legacy plaintext token out of JSON into secure storage.
            final persisted = await tokenStore.writeSecret(
              _tokenSecretKey,
              profile.accessToken,
            );
            if (persisted) {
              await _writeSanitizedFile(profile);
            }
          }
        }
        if (!AppMotion.isTest && _isDefaultDirectory) {
          _cachedDefaultProfile = profile;
          _hasCachedDefaultProfile = true;
        }
        return profile;
      }
    } catch (error) {
      debugPrint('[bangumi_store] read failed: $error');
    }
    if (!AppMotion.isTest && _isDefaultDirectory) {
      _cachedDefaultProfile = null;
      _hasCachedDefaultProfile = true;
    }
    return null;
  }

  Future<void> saveProfile(BangumiProfile profile) async {
    if (!AppMotion.isTest && _isDefaultDirectory) {
      _cachedDefaultProfile = profile;
      _hasCachedDefaultProfile = true;
    }
    try {
      final tokenStore = _tokenStore;
      var stripTokenFromFile = false;
      if (tokenStore != null && profile.accessToken.isNotEmpty) {
        stripTokenFromFile = await tokenStore.writeSecret(
          _tokenSecretKey,
          profile.accessToken,
        );
      }
      if (stripTokenFromFile) {
        await _writeSanitizedFile(profile);
      } else {
        await _writeProfileJson(profile.toJson());
      }
    } catch (error) {
      debugPrint('[bangumi_store] save failed: $error');
    }
  }

  Future<void> _writeSanitizedFile(BangumiProfile profile) {
    final sanitized = profile.toJson()..remove('accessToken');
    return _writeProfileJson(sanitized);
  }

  Future<void> _writeProfileJson(Map<String, dynamic> payload) async {
    if (!await _directory.exists()) {
      await _directory.create(recursive: true);
    }
    await _file.writeAsString(jsonEncode(payload), flush: true);
  }

  Future<void> clearProfile() async {
    if (!AppMotion.isTest && _isDefaultDirectory) {
      _cachedDefaultProfile = null;
      _hasCachedDefaultProfile = true;
    }
    try {
      await _tokenStore?.deleteSecret(_tokenSecretKey);
      final file = _file;
      if (await file.exists()) {
        await file.delete();
      }
    } catch (error) {
      debugPrint('[bangumi_store] clear failed: $error');
    }
  }
}
