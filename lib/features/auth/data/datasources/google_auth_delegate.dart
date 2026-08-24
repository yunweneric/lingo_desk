/// Identity tokens obtained from Google, ready to hand to Firebase.
class GoogleTokens {
  const GoogleTokens({required this.idToken, this.accessToken});

  /// The OIDC identity token. Firebase needs this one; without it the
  /// credential is not usable.
  final String idToken;

  /// Optional OAuth access token. Firebase accepts a credential with only
  /// an id token, so this is passed through when available and skipped
  /// when not.
  final String? accessToken;
}

/// How this platform gets a Google identity token.
///
/// One implementation, because LingoDesk dropped the `google_sign_in`
/// plugin along with the rest of the Firebase SDKs. Every platform with
/// sockets runs the same installed-app OAuth flow; the web, which has no
/// `dart:io`, gets [UnsupportedGoogleAuthDelegate] and email/password only.
///
/// The token this produces goes to Identity Toolkit's `signInWithIdp`,
/// which is the same exchange the plugin used to perform out of sight.
abstract class GoogleAuthDelegate {
  /// Whether this delegate has everything it needs to run.
  bool get isAvailable;

  /// Runs the interactive flow. Returns null when the user dismissed it.
  Future<GoogleTokens?> authenticate();

  /// Clears any provider-side session, so the next sign-in asks again.
  Future<void> signOut();
}

/// Stand-in for platforms with no Google path at all (Linux).
///
/// Reports itself unavailable so the button is never drawn, and throws if
/// something calls it anyway.
class UnsupportedGoogleAuthDelegate implements GoogleAuthDelegate {
  const UnsupportedGoogleAuthDelegate();

  @override
  bool get isAvailable => false;

  @override
  Future<GoogleTokens?> authenticate() async => null;

  @override
  Future<void> signOut() async {}
}
