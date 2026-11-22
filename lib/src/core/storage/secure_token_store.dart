import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/storage/app_storage_path.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureTokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final Map<String, String> _memoryFallback = {};

  /// True when the last secure-storage write could not be persisted.
  ///
  /// The session keeps working from [SecureTokenStore]'s in-memory copy until
  /// the process exits, so this is a warning, not a failure: it explains why a
  /// user who logged in successfully has to log in again after a restart.
  bool get lastWriteFailed => _lastWriteFailed;
  bool _lastWriteFailed = false;

  static const _legacyActiveSessionKey = 'active_server_session_v1';
  static const _accountDirectoryKey = 'server_account_directory_v2';
  static const _activeProfileKey = 'active_server_profile_v2';

  Future<String?> _safeRead(String key) async {
    try {
      final value = await _storage.read(key: key);
      if (value != null) _memoryFallback[key] = value;
      return value ?? _memoryFallback[key];
    } catch (error) {
      debugPrint('[secure_token_store] read failed for $key: $error');
      return _memoryFallback[key];
    }
  }

  /// Writes through to secure storage and reports whether it persisted.
  ///
  /// The failure used to be swallowed here, which turned a locked keystore into
  /// a silent "logged out after restart" and, worse, into a fresh DeviceId on
  /// every launch (see [getOrCreateDeviceId]).
  Future<bool> _safeWrite(String key, String value) async {
    _memoryFallback[key] = value;
    try {
      await _storage.write(key: key, value: value);
      _lastWriteFailed = false;
      return true;
    } catch (error) {
      _lastWriteFailed = true;
      debugPrint('[secure_token_store] write failed for $key: $error');
      return false;
    }
  }

  Future<void> _safeDelete(String key) async {
    _memoryFallback.remove(key);
    try {
      await _storage.delete(key: key);
    } catch (error) {
      debugPrint('[secure_token_store] delete failed for $key: $error');
    }
  }

  /// Returns whether the token was persisted to secure storage.
  Future<bool> write({
    required String serverId,
    required String userId,
    required String token,
  }) {
    return _safeWrite(_tokenKey(serverId, userId), token);
  }

  Future<String?> read({required String serverId, required String userId}) {
    return _safeRead(_tokenKey(serverId, userId));
  }

  Future<void> delete({required String serverId, required String userId}) {
    return _safeDelete(_tokenKey(serverId, userId));
  }

  /// Reads an opaque secret value from secure storage (or in-memory fallback).
  Future<String?> readSecret(String key) => _safeRead(key);

  /// Writes an opaque secret value to secure storage and reports persistence.
  Future<bool> writeSecret(String key, String value) => _safeWrite(key, value);

  /// Deletes an opaque secret value from secure storage and in-memory fallback.
  Future<void> deleteSecret(String key) => _safeDelete(key);

  /// Returns whether the whole session was persisted (token and profile).
  ///
  /// False means this login works until the process exits and then has to be
  /// repeated. Callers still proceed — the in-memory session is valid — but the
  /// user deserves to know before the restart.
  Future<bool> writeSession(AuthenticatedServer account) async {
    var persisted = await write(
      serverId: account.server.serverId,
      userId: account.userId,
      token: account.accessToken,
    );
    final profiles = await _readProfilesWithMigration();
    final profile = ServerProfile.fromSession(account);
    final index = profiles.indexWhere((item) => item.id == profile.id);
    if (index == -1) {
      profiles.add(profile);
    } else {
      profiles[index] = profile;
    }
    persisted = await _writeProfiles(profiles) & persisted;
    persisted = await _safeWrite(_activeProfileKey, profile.id) & persisted;
    await _safeDelete(_legacyActiveSessionKey);
    return persisted;
  }

  Future<ServerAccountState> readSessionState() async {
    try {
      final profiles = await _readProfilesWithMigration();
      final activeProfileId = await _safeRead(_activeProfileKey);
      final accounts = <ServerAccountEntry>[];
      AuthenticatedServer? activeSession;

      for (final profile in profiles) {
        final token = await read(
          serverId: profile.serverId,
          userId: profile.userId,
        );
        final session = token == null || token.isEmpty
            ? null
            : AuthenticatedServer(
                server: profile.server,
                userId: profile.userId,
                userName: profile.userName,
                deviceId: profile.deviceId,
                accessToken: token,
              );
        accounts.add(ServerAccountEntry(profile: profile, session: session));
        if (profile.id == activeProfileId) activeSession = session;
      }

      return ServerAccountState(
        accounts: List.unmodifiable(accounts),
        activeSession: activeSession,
      );
    } on Object catch (error) {
      // Losing the account list silently means the app reopens at onboarding
      // with no explanation, so at least say so.
      debugPrint('[secure_token_store] session state unreadable: $error');
      return const ServerAccountState();
    }
  }

  Future<AuthenticatedServer?> readSession() async {
    return (await readSessionState()).activeSession;
  }

  Future<List<AuthenticatedServer>> readSessions() async {
    final state = await readSessionState();
    return state.accounts
        .map((entry) => entry.session)
        .whereType<AuthenticatedServer>()
        .toList(growable: false);
  }

  Future<void> activateSession(AuthenticatedServer account) async {
    final token = await read(
      serverId: account.server.serverId,
      userId: account.userId,
    );
    if (token == null || token.isEmpty) {
      throw StateError('Cannot activate a signed-out server account.');
    }
    final profiles = await _readProfilesWithMigration();
    final profile = ServerProfile.fromSession(account);
    final index = profiles.indexWhere((item) => item.id == profile.id);
    if (index == -1) {
      profiles.add(profile);
      await _writeProfiles(profiles);
    } else if (!_sameProfile(profiles[index], profile)) {
      profiles[index] = profile;
      await _writeProfiles(profiles);
    }
    await _safeWrite(_activeProfileKey, profile.id);
  }

  Future<void> signOut(AuthenticatedServer account) async {
    await _readProfilesWithMigration();
    try {
      await delete(serverId: account.server.serverId, userId: account.userId);
    } finally {
      final activeProfileId = await _safeRead(_activeProfileKey);
      if (activeProfileId == account.profileId) {
        await _safeDelete(_activeProfileKey);
      }
      await _safeDelete(_legacyActiveSessionKey);
    }
  }

  Future<void> removeProfile(ServerProfile profile) async {
    final profiles = await _readProfilesWithMigration();
    profiles.removeWhere((item) => item.id == profile.id);
    try {
      await delete(serverId: profile.serverId, userId: profile.userId);
    } finally {
      await _writeProfiles(profiles);
      final activeProfileId = await _safeRead(_activeProfileKey);
      if (activeProfileId == profile.id) {
        await _safeDelete(_activeProfileKey);
      }
      await _safeDelete(_legacyActiveSessionKey);
    }
  }

  Future<void> clearSession({AuthenticatedServer? account}) async {
    if (account == null) {
      await _safeDelete(_activeProfileKey);
      await _safeDelete(_legacyActiveSessionKey);
      return;
    }
    await signOut(account);
  }

  /// Returns whether the guessed id could be persisted anywhere durable.
  ///
  /// The id must be stable across launches: the server treats a new one as a
  /// new device. Secure storage is the primary home, but a locked or missing
  /// keystore made this regenerate on every start, so a plain file is kept as a
  /// secondary store — a stable id matters more than its secrecy, since it
  /// identifies the client rather than a credential.
  Future<String> getOrCreateDeviceId() async {
    const key = 'client_device_id';
    final existing = await _safeRead(key);
    if (existing != null && existing.isNotEmpty) {
      await _rememberDeviceIdOnDisk(existing);
      return existing;
    }

    final fromDisk = await _readDeviceIdFromDisk();
    if (fromDisk != null) {
      // Re-seed secure storage with the id this machine has been using.
      await _safeWrite(key, fromDisk);
      return fromDisk;
    }

    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await _safeWrite(key, id);
    await _rememberDeviceIdOnDisk(id);
    return id;
  }

  File? get _deviceIdFile {
    try {
      return File(
        '${AppStoragePath.defaultDirectory.path}'
        '${Platform.pathSeparator}device_id.txt',
      );
    } catch (_) {
      return null;
    }
  }

  Future<String?> _readDeviceIdFromDisk() async {
    final file = _deviceIdFile;
    if (file == null) return null;
    try {
      if (!await file.exists()) return null;
      final value = (await file.readAsString()).trim();
      return value.isEmpty ? null : value;
    } catch (error) {
      debugPrint('[secure_token_store] device id file unreadable: $error');
      return null;
    }
  }

  Future<void> _rememberDeviceIdOnDisk(String id) async {
    final file = _deviceIdFile;
    if (file == null) return;
    try {
      if (await file.exists() && (await file.readAsString()).trim() == id) {
        return;
      }
      await file.parent.create(recursive: true);
      await file.writeAsString(id);
    } catch (error) {
      debugPrint('[secure_token_store] device id file unwritable: $error');
    }
  }

  Future<List<ServerProfile>> _readProfilesWithMigration() async {
    final raw = await _safeRead(_accountDirectoryKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        return _decodeProfiles(raw);
      } on FormatException {
        return <ServerProfile>[];
      } catch (_) {
        return <ServerProfile>[];
      }
    }

    final legacy = await _readLegacyProfile();
    if (legacy == null) return <ServerProfile>[];
    await _writeProfiles([legacy]);
    await _safeWrite(_activeProfileKey, legacy.id);
    await _safeDelete(_legacyActiveSessionKey);
    return [legacy];
  }

  Future<ServerProfile?> _readLegacyProfile() async {
    final raw = await _safeRead(_legacyActiveSessionKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final deviceId = _string(
        decoded['deviceId'],
        await getOrCreateDeviceId(),
      );
      return _profileFromJson({...decoded, 'deviceId': deviceId});
    } catch (_) {
      return null;
    }
  }

  List<ServerProfile> _decodeProfiles(String raw) {
    try {
      final decoded = jsonDecode(raw);
      final values = decoded is Map<String, dynamic>
          ? decoded['profiles']
          : null;
      if (values is! List) return <ServerProfile>[];
      return values
          .whereType<Map<String, dynamic>>()
          .map(_profileFromJson)
          .whereType<ServerProfile>()
          .toList(growable: true);
    } catch (_) {
      return <ServerProfile>[];
    }
  }

  ServerProfile? _profileFromJson(Map<String, dynamic> data) {
    final serverId = _string(data['serverId'], '');
    final userId = _string(data['userId'], '');
    final apiBaseUri = Uri.tryParse('${data['apiBaseUri']}');
    if (serverId.isEmpty ||
        userId.isEmpty ||
        apiBaseUri == null ||
        !apiBaseUri.hasScheme ||
        (apiBaseUri.scheme != 'http' && apiBaseUri.scheme != 'https')) {
      return null;
    }
    final kind = data['kind'] == ServerKind.emby.name
        ? ServerKind.emby
        : ServerKind.jellyfin;
    return ServerProfile(
      id: serverProfileId(serverId, userId),
      kind: kind,
      name: _string(data['name'], kind.label),
      version: _string(data['version'], ''),
      apiBaseUri: apiBaseUri,
      serverId: serverId,
      userId: userId,
      userName: _string(data['userName'], '用户'),
      deviceId: _string(data['deviceId'], ''),
    );
  }

  Future<bool> _writeProfiles(List<ServerProfile> profiles) {
    return _safeWrite(
      _accountDirectoryKey,
      jsonEncode({
        'version': 2,
        'profiles': [for (final profile in profiles) _profileJson(profile)],
      }),
    );
  }

  Map<String, String> _profileJson(ServerProfile profile) {
    return {
      'id': profile.id,
      'kind': profile.kind.name,
      'name': profile.name,
      'version': profile.version,
      'apiBaseUri': profile.apiBaseUri.toString(),
      'serverId': profile.serverId,
      'userId': profile.userId,
      'userName': profile.userName,
      'deviceId': profile.deviceId,
    };
  }

  bool _sameProfile(ServerProfile first, ServerProfile second) {
    return first.id == second.id &&
        first.kind == second.kind &&
        first.name == second.name &&
        first.version == second.version &&
        first.apiBaseUri == second.apiBaseUri &&
        first.userName == second.userName &&
        first.deviceId == second.deviceId;
  }

  String _tokenKey(String serverId, String userId) {
    return 'server_token_${serverId}_$userId';
  }

  String _string(Object? value, String fallback) {
    return value is String && value.isNotEmpty ? value : fallback;
  }
}
