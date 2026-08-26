/// SharedPreferences keys shared across features.
///
/// Both `app_management` (for dashboard stats) and `translation_editor`
/// (for the workspace) read the per-app translation blob, so the key
/// builders live in core.
class StorageKeys {
  const StorageKeys._();

  /// JSON array of app metadata objects.
  static const apps = 'lingo_desk_apps';

  /// JSON blob with the translation entries of a single app.
  static String translations(String appId) => 'lingo_desk_translations_$appId';

  /// Baseline for the three-way merge: what the app's linked project
  /// folder held the last time it was read.
  static String diskSnapshot(String appId) => 'lingo_desk_disk_snapshot_$appId';

  /// Baseline for the three-way merge against the signed-in user's cloud
  /// workspace.
  static String cloudSnapshot(String appId) =>
      'lingo_desk_cloud_snapshot_$appId';

  /// App-level preferences.
  static const themeMode = 'lingo_desk_theme_mode';

  /// Id of the chosen palette (see `LingoDeskThemeVariant.id`).
  static const themeVariant = 'lingo_desk_theme_variant';
  static const uiLanguage = 'lingo_desk_ui_language';
  static const onboardingComplete = 'lingo_desk_onboarding_complete';

  /// Local profile shown in the sidebar footer and the settings page.
  static const profileName = 'lingo_desk_profile_name';
  static const profileEmail = 'lingo_desk_profile_email';

  /// Target locales pre-selected when creating a new app.
  static const defaultTargetLanguages = 'lingo_desk_default_target_languages';

  /// Whether the editor's language band is open. One flag for every app:
  /// the choice is about how much of the window the band should take,
  /// which does not change from one project to the next.
  static const editorLanguagesExpanded = 'lingo_desk_editor_languages_open';

  /// Whether the app may ask GitHub about newer releases on its own.
  static const updateChecksEnabled = 'lingo_desk_update_checks_enabled';

  /// When the last completed check finished, as epoch milliseconds, so a
  /// launch-time check does not fire again on every window open.
  static const lastUpdateCheckAt = 'lingo_desk_update_last_check_at';

  /// A release tag the user has said they do not want, stored exactly as
  /// GitHub published it.
  static const skippedUpdateVersion = 'lingo_desk_update_skipped_version';

  /// AI translation keys. The metadata list (id, provider, label, model) is
  /// a plain preference; each secret lives in the platform keychain under
  /// [aiApiKey], addressed by the entry's id.
  static const aiKeys = 'lingo_desk_ai_keys';
  static const aiActiveKeyId = 'lingo_desk_ai_active_key_id';

  /// Secure-storage key holding one entry's API key.
  static String aiApiKey(String id) => 'lingo_desk_ai_api_key_$id';

  /// Refresh token for the signed-in cloud account.
  ///
  /// Lives in the platform keychain when one is reachable, with the same
  /// plaintext fallback as the AI keys — see [AuthSessionStore].
  static const authRefreshToken = 'lingo_desk_auth_refresh_token';

  /// Cached profile of the signed-in account, so the sidebar can render
  /// before the refresh call returns.
  static const authUser = 'lingo_desk_auth_user';

  /// Pre-list layout: one key per provider, no metadata. Read once so a key
  /// saved by an earlier build is carried into the list instead of lost.
  static const legacyAiProvider = 'lingo_desk_ai_provider';

  static String legacyAiModel(String provider) =>
      'lingo_desk_ai_model_$provider';
}
