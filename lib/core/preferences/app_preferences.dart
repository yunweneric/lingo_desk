import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/storage_keys.dart';
import '../theme/lingo_desk_palette.dart';

/// Thin wrapper around [SharedPreferences] for app-level preferences:
/// theme mode, theme variant, UI language, the onboarding-completed flag, the local
/// profile, the default target locales for new apps, and the non-secret
/// half of the AI settings (the keys themselves live in [AiCredentialStore]).
class AppPreferences {
  const AppPreferences(this._preferences);

  final SharedPreferences _preferences;

  ThemeMode get themeMode {
    final value = _preferences.getString(StorageKeys.themeMode);
    return switch (value) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) {
    return _preferences.setString(StorageKeys.themeMode, mode.name);
  }

  LingoDeskThemeVariant get themeVariant => LingoDeskThemeVariant.fromId(
    _preferences.getString(StorageKeys.themeVariant),
  );

  Future<void> setThemeVariant(LingoDeskThemeVariant variant) {
    return _preferences.setString(StorageKeys.themeVariant, variant.id);
  }

  String get uiLanguage =>
      _preferences.getString(StorageKeys.uiLanguage) ?? 'en';

  Future<void> setUiLanguage(String language) {
    return _preferences.setString(StorageKeys.uiLanguage, language);
  }

  bool get onboardingComplete =>
      _preferences.getBool(StorageKeys.onboardingComplete) ?? false;

  Future<void> setOnboardingComplete(bool complete) {
    return _preferences.setBool(StorageKeys.onboardingComplete, complete);
  }

  String get profileName =>
      _preferences.getString(StorageKeys.profileName) ?? 'Local workspace';

  Future<void> setProfileName(String name) {
    return _preferences.setString(StorageKeys.profileName, name);
  }

  String get profileEmail =>
      _preferences.getString(StorageKeys.profileEmail) ?? '';

  Future<void> setProfileEmail(String email) {
    return _preferences.setString(StorageKeys.profileEmail, email);
  }

  List<String> get defaultTargetLanguages =>
      _preferences.getStringList(StorageKeys.defaultTargetLanguages) ??
      const [];

  Future<void> setDefaultTargetLanguages(List<String> languages) {
    return _preferences.setStringList(
      StorageKeys.defaultTargetLanguages,
      languages,
    );
  }

  /// Whether the app may ask GitHub about newer releases on its own.
  ///
  /// On by default. An app that quietly rots is worse for the user than one
  /// request a day they can turn off in a single switch, and the Updates
  /// pane says exactly what the request sends.
  /// Null until the user has opened or closed the band themselves, so the
  /// first visit can pick a default from how many languages there are.
  bool? get editorLanguagesExpanded =>
      _preferences.getBool(StorageKeys.editorLanguagesExpanded);

  Future<void> setEditorLanguagesExpanded(bool expanded) {
    return _preferences.setBool(StorageKeys.editorLanguagesExpanded, expanded);
  }

  bool get updateChecksEnabled =>
      _preferences.getBool(StorageKeys.updateChecksEnabled) ?? true;

  Future<void> setUpdateChecksEnabled(bool enabled) {
    return _preferences.setBool(StorageKeys.updateChecksEnabled, enabled);
  }

  /// When the last completed check finished.
  DateTime? get lastUpdateCheckAt {
    final raw = _preferences.getInt(StorageKeys.lastUpdateCheckAt);
    return raw == null ? null : DateTime.fromMillisecondsSinceEpoch(raw);
  }

  Future<void> setLastUpdateCheckAt(DateTime? at) {
    if (at == null) {
      return _preferences.remove(StorageKeys.lastUpdateCheckAt);
    }
    return _preferences.setInt(
      StorageKeys.lastUpdateCheckAt,
      at.millisecondsSinceEpoch,
    );
  }

  /// A release tag the user has said they do not want.
  ///
  /// Stored as the tag exactly as GitHub published it, so the comparison is
  /// an equality on the same string rather than a second version parse that
  /// could disagree with the first. Skipping one version does not stop the
  /// next.
  String? get skippedUpdateVersion =>
      _preferences.getString(StorageKeys.skippedUpdateVersion);

  Future<void> setSkippedUpdateVersion(String? tag) {
    if (tag == null) {
      return _preferences.remove(StorageKeys.skippedUpdateVersion);
    }
    return _preferences.setString(StorageKeys.skippedUpdateVersion, tag);
  }

  /// Metadata for every saved AI key, one JSON object per entry. The
  /// secrets are not here — see `AiCredentialStore`.
  List<String> get aiKeys =>
      _preferences.getStringList(StorageKeys.aiKeys) ?? const [];

  Future<void> setAiKeys(List<String> entries) {
    return _preferences.setStringList(StorageKeys.aiKeys, entries);
  }

  /// Id of the key translation runs use, or null when none is chosen.
  String? get aiActiveKeyId =>
      _preferences.getString(StorageKeys.aiActiveKeyId);

  Future<void> setAiActiveKeyId(String? id) {
    return id == null
        ? _preferences.remove(StorageKeys.aiActiveKeyId)
        : _preferences.setString(StorageKeys.aiActiveKeyId, id);
  }

  /// Pre-list provider selection, read only while migrating.
  String? get legacyAiProvider =>
      _preferences.getString(StorageKeys.legacyAiProvider);

  String? legacyAiModel(String provider) =>
      _preferences.getString(StorageKeys.legacyAiModel(provider));

  Future<void> clearLegacyAiSettings(List<String> providerIds) async {
    await _preferences.remove(StorageKeys.legacyAiProvider);
    for (final id in providerIds) {
      await _preferences.remove(StorageKeys.legacyAiModel(id));
    }
  }
}
