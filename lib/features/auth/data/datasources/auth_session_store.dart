import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/constants/storage_keys.dart';
import '../../domain/entities/auth_user.dart';

/// Persists just enough to restore a session on the next launch: the
/// refresh token, and a cached copy of the profile.
///
/// The refresh token is the only real secret here — an id token expires in
/// an hour, so it is never written down. Storage mirrors
/// `AiCredentialStore`: keychain when one is reachable, plaintext
/// preferences when it is not. An ad-hoc-signed macOS build gets
/// `errSecMissingEntitlement` for every keychain call, and refusing to
/// remember the session at all would be worse than the fallback, which is
/// no less safe than the AI keys already sitting beside it.
class AuthSessionStore {
  AuthSessionStore({
    required FlutterSecureStorage secureStorage,
    required SharedPreferences preferences,
  }) : _secure = secureStorage,
       _preferences = preferences;

  final FlutterSecureStorage _secure;
  final SharedPreferences _preferences;

  static const defaultSecureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<String?> readRefreshToken() async {
    try {
      final value = await _secure.read(key: StorageKeys.authRefreshToken);
      if (value != null && value.isNotEmpty) {
        return value;
      }
    } on PlatformException {
      // Keychain unreachable; fall through to the plaintext copy.
    } on MissingPluginException {
      // Same, on a platform without the plugin.
    }
    final fallback = _preferences.getString(StorageKeys.authRefreshToken);
    return (fallback == null || fallback.isEmpty) ? null : fallback;
  }

  Future<void> writeRefreshToken(String token) async {
    try {
      await _secure.write(key: StorageKeys.authRefreshToken, value: token);
      // Clear anything an earlier fallback run left in plaintext, so the
      // secret does not linger in two places.
      await _preferences.remove(StorageKeys.authRefreshToken);
      return;
    } on PlatformException {
      // Fall through.
    } on MissingPluginException {
      // Fall through.
    }
    await _preferences.setString(StorageKeys.authRefreshToken, token);
  }

  Future<void> clear() async {
    try {
      await _secure.delete(key: StorageKeys.authRefreshToken);
    } on PlatformException {
      // Nothing to do; the plaintext copy is removed either way.
    } on MissingPluginException {
      // Same.
    }
    await _preferences.remove(StorageKeys.authRefreshToken);
    await _preferences.remove(StorageKeys.authUser);
  }

  /// The last known profile, so the first frame after launch can show who
  /// is signed in without waiting on the network.
  AuthUser? readUser() {
    final raw = _preferences.getString(StorageKeys.authUser);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final json = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final uid = json['uid'] as String?;
      if (uid == null || uid.isEmpty) {
        return null;
      }
      return AuthUser(
        uid: uid,
        email: json['email'] as String? ?? '',
        displayName: json['displayName'] as String?,
        photoUrl: json['photoUrl'] as String?,
        isEmailVerified: json['isEmailVerified'] as bool? ?? false,
      );
    } on FormatException {
      return null;
    }
  }

  Future<void> writeUser(AuthUser user) {
    return _preferences.setString(
      StorageKeys.authUser,
      jsonEncode({
        'uid': user.uid,
        'email': user.email,
        if (user.displayName != null) 'displayName': user.displayName,
        if (user.photoUrl != null) 'photoUrl': user.photoUrl,
        'isEmailVerified': user.isEmailVerified,
      }),
    );
  }
}
