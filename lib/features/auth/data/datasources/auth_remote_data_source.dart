import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../../core/errors/exceptions.dart';
import '../../../../core/firebase/cloud_availability.dart';
import '../../../../core/firebase/firebase_config.dart';
import '../../../../core/localization/export.dart';
import '../../domain/entities/auth_user.dart';
import 'auth_session_store.dart';
import 'google_auth_delegate.dart';

/// Everything that talks to Firebase Authentication, over its REST API.
///
/// The plugin used to own the session; here we do. That means one extra
/// responsibility — refreshing the id token before it expires — and one
/// fewer native dependency on every platform. Identity Toolkit issues
/// tokens with a one-hour life and a long-lived refresh token, so the
/// session survives restarts through [AuthSessionStore] without ever
/// writing an id token down.
abstract class AuthRemoteDataSource {
  AuthUser? get currentUser;

  Stream<AuthUser?> authStateChanges();

  /// A valid id token for a Firestore call, refreshed if it is close to
  /// expiring. Null when nobody is signed in.
  Future<String?> idToken();

  /// Restores a session from the stored refresh token, if there is one.
  Future<void> restore();

  Future<AuthUser> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  });

  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  });

  /// Returns null when the user dismissed the Google flow.
  Future<AuthUser?> signInWithGoogle();

  Future<void> sendPasswordReset(String email);

  Future<void> signOut();
}

class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  AuthRemoteDataSourceImpl({
    required http.Client client,
    required AuthSessionStore sessionStore,
    required GoogleAuthDelegate googleDelegate,
    bool Function()? cloudEnabled,
  }) : _client = client,
       _store = sessionStore,
       _google = googleDelegate,
       _cloudEnabled = cloudEnabled ?? _configuredCloud;

  /// Whether a project is configured, read through a function so a test can
  /// exercise the request path without build-time defines.
  ///
  /// `--dart-define` values are baked in at compile time, so a plain
  /// `flutter test` run always looks unconfigured — which would make every
  /// call bail out before reaching the code worth testing.
  final bool Function() _cloudEnabled;

  static bool _configuredCloud() => CloudAvailability.isEnabled;

  final http.Client _client;
  final AuthSessionStore _store;
  final GoogleAuthDelegate _google;

  final _users = StreamController<AuthUser?>.broadcast();

  AuthUser? _user;
  String? _idToken;
  String? _refreshToken;
  DateTime? _expiresAt;

  /// Refresh this long before expiry, so a call that starts just under the
  /// wire does not land just over it.
  static const _refreshMargin = Duration(minutes: 2);

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> authStateChanges() => _users.stream;

  @override
  Future<void> restore() async {
    if (!_cloudEnabled()) {
      return;
    }
    // Show the cached profile immediately; the refresh below corrects it if
    // anything changed, and clears it if the token was revoked.
    _user = _store.readUser();

    final refresh = await _store.readRefreshToken();
    if (refresh == null) {
      _user = null;
      return;
    }
    _refreshToken = refresh;
    try {
      await _refresh();
      // The cached profile can be stale — a display name changed on another
      // device, an email finally verified — so re-read it while we are here.
      await _reloadProfile();
    } on AuthException {
      // The refresh token was revoked or the project changed under us.
      // Signing out locally is the honest outcome.
      await signOut();
    }
  }

  @override
  Future<String?> idToken() async {
    if (_refreshToken == null) {
      return null;
    }
    final expiry = _expiresAt;
    if (_idToken == null ||
        expiry == null ||
        DateTime.now().isAfter(expiry.subtract(_refreshMargin))) {
      await _refresh();
    }
    return _idToken;
  }

  @override
  Future<AuthUser> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final body = await _post('signUp', {
      'email': email,
      'password': password,
      'returnSecureToken': true,
    });
    _adopt(body);

    if (displayName != null && displayName.isNotEmpty) {
      await _post('update', {
        'idToken': _idToken,
        'displayName': displayName,
        'returnSecureToken': false,
      });
    }
    return _reloadProfile();
  }

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _adopt(
      await _post('signInWithPassword', {
        'email': email,
        'password': password,
        'returnSecureToken': true,
      }),
    );
    return _reloadProfile();
  }

  @override
  Future<AuthUser?> signInWithGoogle() async {
    if (!_google.isAvailable) {
      throw AuthException(LocaleKeys.errorsAuthGoogleUnavailable.tr());
    }
    final tokens = await _google.authenticate();
    if (tokens == null) {
      return null; // Consent screen dismissed.
    }

    final body = await _post('signInWithIdp', {
      // Identity Toolkit wants the provider response as a form-encoded
      // blob rather than fields, which is why this looks like a query
      // string inside a JSON body.
      'postBody': 'id_token=${tokens.idToken}&providerId=google.com',
      'requestUri': 'http://localhost',
      'returnSecureToken': true,
    });

    // A *successful* response that signs nobody in. Firebase projects
    // default to one account per email address, so a Google sign-in for an
    // address that already has a password account comes back 200 with
    // `needConfirmation` and no tokens. Left to fall through it reads as
    // "no token", which tells the user nothing about what to do next —
    // and what they have to do is sign in with their password first.
    if (body['needConfirmation'] == true) {
      throw AuthException(
        LocaleKeys.errorsAuthGoogleAccountExists.tr(
          namedArgs: {'email': '${body['email'] ?? ''}'},
        ),
      );
    }

    _adopt(body);
    return _reloadProfile();
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    await _post('sendOobCode', {
      'requestType': 'PASSWORD_RESET',
      'email': email,
    });
  }

  @override
  Future<void> signOut() async {
    // Clear the provider session too, so the next Google sign-in asks
    // rather than silently reusing the same account.
    await _google.signOut();
    await _store.clear();
    _user = null;
    _idToken = null;
    _refreshToken = null;
    _expiresAt = null;
    _users.add(null);
  }

  // -------------------------------------------------------------------

  /// Takes the tokens out of a sign-in/sign-up response and remembers them.
  void _adopt(Map<String, dynamic> body) {
    final id = body['idToken'] as String?;
    final refresh = body['refreshToken'] as String?;
    if (id == null || refresh == null) {
      throw AuthException(
        LocaleKeys.errorsAuthGeneric.tr(namedArgs: {'error': 'no token'}),
      );
    }
    _idToken = id;
    _refreshToken = refresh;
    _expiresAt = _expiryFrom(body['expiresIn']);
  }

  /// Exchanges the refresh token for a fresh id token.
  Future<void> _refresh() async {
    final refresh = _refreshToken;
    if (refresh == null) {
      throw AuthException(LocaleKeys.errorsAuthUnavailable.tr());
    }

    final response = await _send(
      () => _client.post(
        FirebaseConfig.refreshEndpoint,
        headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {'grant_type': 'refresh_token', 'refresh_token': refresh},
      ),
    );

    _idToken = response['id_token'] as String?;
    _refreshToken = response['refresh_token'] as String? ?? refresh;
    _expiresAt = _expiryFrom(response['expires_in']);
    await _store.writeRefreshToken(_refreshToken!);
  }

  /// Reads the account back from the server and publishes it.
  ///
  /// Sign-in responses carry some of this, but `lookup` is the one source
  /// that always has the verified flag and the current display name.
  Future<AuthUser> _reloadProfile() async {
    final body = await _post('lookup', {'idToken': _idToken});
    final users = body['users'];
    final first = (users is List && users.isNotEmpty) ? users.first : null;
    final json = first is Map ? Map<String, dynamic>.from(first) : null;

    final user = AuthUser(
      uid: json?['localId'] as String? ?? '',
      email: json?['email'] as String? ?? '',
      displayName: json?['displayName'] as String?,
      photoUrl: json?['photoUrl'] as String?,
      isEmailVerified: json?['emailVerified'] as bool? ?? false,
    );

    _user = user;
    await _store.writeRefreshToken(_refreshToken!);
    await _store.writeUser(user);
    _users.add(user);
    return user;
  }

  static DateTime? _expiryFrom(Object? expiresIn) {
    final seconds = int.tryParse('${expiresIn ?? ''}');
    return seconds == null
        ? null
        : DateTime.now().add(Duration(seconds: seconds));
  }

  /// POSTs a JSON body to an Identity Toolkit method.
  Future<Map<String, dynamic>> _post(String method, Map<String, Object?> body) {
    if (!_cloudEnabled()) {
      throw AuthException(LocaleKeys.errorsAuthUnavailable.tr());
    }
    return _send(
      () => _client.post(
        FirebaseConfig.authEndpoint(method),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ),
    );
  }

  /// Runs a request and turns anything other than a 2xx into an
  /// [AuthException] carrying a message the user can act on.
  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request,
  ) async {
    final http.Response response;
    try {
      response = await request();
    } on Exception {
      // No connection, DNS failure, TLS problem: all the same to the user.
      throw AuthException(LocaleKeys.errorsAuthNetwork.tr());
    }

    final Map<String, dynamic> body;
    try {
      body = response.body.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    } on FormatException {
      throw AuthException(
        LocaleKeys.errorsAuthGeneric.tr(
          namedArgs: {'error': '${response.statusCode}'},
        ),
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }

    final error = body['error'];
    final raw = error is Map ? '${error['message'] ?? ''}' : '';
    throw AuthException(_messageFor(raw, response.statusCode));
  }

  /// Maps Identity Toolkit's error codes to localized copy.
  ///
  /// `INVALID_LOGIN_CREDENTIALS` is what newer projects return for both a
  /// wrong password and an unknown account — deliberately vague on
  /// Google's side, so it is grouped with the others here.
  static String _messageFor(String raw, int status) {
    // Some come back with detail appended, e.g.
    // "WEAK_PASSWORD : Password should be at least 6 characters".
    final code = raw.split(':').first.trim();
    return switch (code) {
      'EMAIL_EXISTS' => LocaleKeys.errorsAuthEmailInUse.tr(),
      'INVALID_EMAIL' => LocaleKeys.errorsAuthInvalidEmail.tr(),
      'WEAK_PASSWORD' => LocaleKeys.errorsAuthWeakPassword.tr(),
      'EMAIL_NOT_FOUND' ||
      'INVALID_PASSWORD' ||
      'INVALID_LOGIN_CREDENTIALS' => LocaleKeys.errorsAuthWrongCredentials.tr(),
      'USER_DISABLED' => LocaleKeys.errorsAuthUserDisabled.tr(),
      'TOO_MANY_ATTEMPTS_TRY_LATER' =>
        LocaleKeys.errorsAuthTooManyRequests.tr(),
      'TOKEN_EXPIRED' ||
      'INVALID_REFRESH_TOKEN' ||
      'USER_NOT_FOUND' => LocaleKeys.errorsAuthSessionExpired.tr(),
      // The identity token was well-formed but Firebase would not take it,
      // nearly always because the OAuth client that minted it is not one
      // this project accepts. Worth naming, because the generic message
      // sends people looking in entirely the wrong place.
      'INVALID_IDP_RESPONSE' ||
      'MISSING_OR_INVALID_NONCE' => LocaleKeys.errorsAuthGoogleRejected.tr(),
      'FEDERATED_USER_ID_ALREADY_LINKED' =>
        LocaleKeys.errorsAuthGoogleAlreadyLinked.tr(),
      // CONFIGURATION_NOT_FOUND is what a brand-new project returns before
      // Authentication has ever been opened in the console, and
      // OPERATION_NOT_ALLOWED once it has but this provider is off. The
      // user action is the same for both, so the message is too.
      'OPERATION_NOT_ALLOWED' ||
      'CONFIGURATION_NOT_FOUND' ||
      'ADMIN_ONLY_OPERATION' => LocaleKeys.errorsAuthProviderDisabled.tr(),
      _ => LocaleKeys.errorsAuthGeneric.tr(
        namedArgs: {'error': raw.isEmpty ? '$status' : raw},
      ),
    };
  }
}
