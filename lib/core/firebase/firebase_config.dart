/// The app's Firebase configuration, supplied entirely at build time.
///
/// LingoDesk talks to Firebase over its **REST APIs** rather than the
/// FlutterFire plugins. That is a deliberate choice: the native SDKs exist
/// for realtime listeners and offline persistence, and this app uses
/// neither — local storage is the source of truth and sync is a manual
/// push/pull. Paying for those features would mean CocoaPods on Apple, the
/// Google Services plugin on Android, the C++ SDK on Windows, and no Linux
/// support at all. REST needs none of it and works the same everywhere.
///
/// So the whole configuration is two values, passed via `--dart-define`
/// from a gitignored env file:
///
/// ```bash
/// fvm flutter run -d macos --dart-define-from-file=env/dev.env.json
/// ```
///
/// Nothing is required. With no values supplied [isConfigured] is false and
/// the cloud surface is absent — the normal state for a fresh clone and for
/// CI. See `docs/firebase.md`, and `env/env.example.json` for the keys.
class FirebaseConfig {
  const FirebaseConfig._();

  /// Firebase project id, e.g. `my-project-dev`.
  static const String projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');

  /// Web API key for the project.
  ///
  /// Must be the **Web** key, not the Android or iOS one: Firebase creates
  /// those with platform restrictions that reject plain HTTPS calls, while
  /// the web key is unrestricted by default. One key serves every platform
  /// because every platform makes the same REST call.
  static const String apiKey = String.fromEnvironment('FIREBASE_API_KEY');

  /// OAuth client id for the installed-app Google flow.
  ///
  /// One "Desktop app" client covers every platform here, because the
  /// loopback flow is the same code on all of them.
  static const String googleClientId = String.fromEnvironment(
    'GOOGLE_OAUTH_CLIENT_ID',
  );

  /// Companion secret for [googleClientId].
  ///
  /// RFC 8252 §8.5 is explicit that an installed app cannot keep a secret,
  /// and PKCE is what actually protects the exchange. Kept out of the repo
  /// regardless.
  static const String googleClientSecret = String.fromEnvironment(
    'GOOGLE_OAUTH_CLIENT_SECRET',
  );

  /// Whether a project has been wired up.
  static bool get isConfigured => projectId.isNotEmpty && apiKey.isNotEmpty;

  /// Whether the Google sign-in button should be offered.
  static bool get hasGoogleClient => googleClientId.isNotEmpty;

  // ---- Endpoints -------------------------------------------------------

  /// Identity Toolkit, for everything to do with accounts.
  static Uri authEndpoint(String method) => Uri.parse(
    'https://identitytoolkit.googleapis.com/v1/accounts:$method?key=$apiKey',
  );

  /// Secure Token service, for exchanging a refresh token.
  static Uri get refreshEndpoint =>
      Uri.parse('https://securetoken.googleapis.com/v1/token?key=$apiKey');

  /// Root of the project's default Firestore database.
  static String get firestoreRoot =>
      'https://firestore.googleapis.com/v1/projects/$projectId'
      '/databases/(default)/documents';

  /// Absolute URL for a document or collection [path] such as
  /// `users/abc/apps/def`.
  static Uri firestore(String path, {Map<String, String>? query}) =>
      Uri.parse('$firestoreRoot/$path').replace(queryParameters: query);
}
