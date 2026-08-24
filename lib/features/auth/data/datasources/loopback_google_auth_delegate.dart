import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/errors/exceptions.dart';
import '../../../../core/firebase/firebase_config.dart';
import '../../../../core/localization/export.dart';
import 'google_auth_delegate.dart';

/// Google sign-in for every platform that has sockets.
///
/// This replaced the `google_sign_in` plugin outright. The plugin covered
/// some platforms and not others, and on Apple it needed the reversed
/// client id registered as a URL scheme in a tracked `Info.plist`. This
/// flow needs no native configuration anywhere, which is both one code path
/// instead of two and nothing project-specific in the repo.
///
/// Implements the installed-app flow of RFC 8252: bind an ephemeral port on
/// the loopback interface, open the system browser at Google's consent
/// screen, catch the redirect, then exchange the code for tokens. PKCE
/// (RFC 7636) protects the exchange, which is what makes it safe for a
/// client that cannot keep a secret.
///
/// Nothing here touches Firebase — it only produces the id token that
/// `AuthRemoteDataSource` hands to `signInWithCredential`, exactly as the
/// plugin path does.
class LoopbackGoogleAuthDelegate implements GoogleAuthDelegate {
  LoopbackGoogleAuthDelegate({
    required http.Client client,
    String? clientId,
    String? clientSecret,
  }) : _client = client,
       _clientId = clientId ?? FirebaseConfig.googleClientId,
       _clientSecret = clientSecret ?? FirebaseConfig.googleClientSecret;

  final http.Client _client;
  final String _clientId;
  final String _clientSecret;

  static final Uri _authorizationEndpoint = Uri.parse(
    'https://accounts.google.com/o/oauth2/v2/auth',
  );
  static final Uri _tokenEndpoint = Uri.parse(
    'https://oauth2.googleapis.com/token',
  );

  /// How long to wait at the consent screen before giving up and freeing
  /// the port.
  static const Duration _timeout = Duration(minutes: 5);

  @override
  bool get isAvailable => _clientId.isNotEmpty;

  @override
  Future<GoogleTokens?> authenticate() async {
    if (!isAvailable) {
      throw AuthException(LocaleKeys.errorsAuthGoogleUnavailable.tr());
    }

    final verifier = _randomString(64);
    final state = _randomString(24);

    // Port 0 lets the OS pick a free one; the redirect URI is only known
    // after binding, which is why the server starts first.
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirectUri = 'http://127.0.0.1:${server.port}';

    try {
      final authorizeUrl = _authorizationEndpoint.replace(
        queryParameters: {
          'client_id': _clientId,
          'redirect_uri': redirectUri,
          'response_type': 'code',
          'scope': 'openid email profile',
          'code_challenge': _codeChallengeFor(verifier),
          'code_challenge_method': 'S256',
          'state': state,
          // Without this Google may skip returning an id token on a
          // repeat sign-in, which is the only token that matters here.
          'prompt': 'select_account',
        },
      );

      if (!await launchUrl(
        authorizeUrl,
        mode: LaunchMode.externalApplication,
      )) {
        throw AuthException(
          LocaleKeys.errorsAuthGoogleFailed.tr(
            namedArgs: {'error': authorizeUrl.host},
          ),
        );
      }

      final code = await _awaitRedirect(server, state);
      if (code == null) {
        return null; // Consent screen dismissed.
      }

      return _exchange(code: code, verifier: verifier, redirect: redirectUri);
    } finally {
      await server.close(force: true);
    }
  }

  @override
  Future<void> signOut() async {
    // Nothing is cached on this side: the browser owns the Google session
    // and `prompt=select_account` makes the next run ask again anyway.
  }

  /// Waits for Google to redirect back, answers the browser, and returns
  /// the authorization code.
  ///
  /// Returns null when the user denied consent or the wait timed out.
  Future<String?> _awaitRedirect(HttpServer server, String state) async {
    final HttpRequest request;
    try {
      request = await server.first.timeout(_timeout);
    } on TimeoutException {
      return null;
    }

    final params = request.uri.queryParameters;
    final code = params['code'];
    final error = params['error'];
    // A mismatched state means the response did not come from the request
    // we started, so it is refused rather than exchanged.
    final isValid = params['state'] == state;

    await _respond(
      request,
      code != null && isValid
          ? LocaleKeys.authBrowserSuccess.tr()
          : LocaleKeys.authBrowserFailed.tr(),
    );

    if (error != null || !isValid) {
      return null;
    }
    return code;
  }

  /// Writes the small "you can close this tab" page and closes the socket.
  Future<void> _respond(HttpRequest request, String message) async {
    request.response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = ContentType.html
      ..write(
        '<!doctype html><html><head><meta charset="utf-8">'
        '<title>LingoDesk</title></head>'
        '<body style="font-family:system-ui;padding:3rem;text-align:center">'
        '<p>${const HtmlEscape().convert(message)}</p>'
        '<p>${const HtmlEscape().convert(LocaleKeys.authBrowserClose.tr())}</p>'
        '</body></html>',
      );
    await request.response.close();
  }

  /// Trades the authorization code plus the PKCE verifier for tokens.
  Future<GoogleTokens> _exchange({
    required String code,
    required String verifier,
    required String redirect,
  }) async {
    final http.Response response;
    try {
      response = await _client.post(
        _tokenEndpoint,
        headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {
          'client_id': _clientId,
          if (_clientSecret.isNotEmpty) 'client_secret': _clientSecret,
          'code': code,
          'code_verifier': verifier,
          'grant_type': 'authorization_code',
          'redirect_uri': redirect,
        },
      );
    } on Exception catch (e) {
      throw AuthException(
        LocaleKeys.errorsAuthGoogleFailed.tr(namedArgs: {'error': '$e'}),
      );
    }

    if (response.statusCode != 200) {
      throw AuthException(
        LocaleKeys.errorsAuthGoogleFailed.tr(
          namedArgs: {'error': '${response.statusCode}'},
        ),
      );
    }

    final Map<String, dynamic> body;
    try {
      body = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    } on FormatException {
      throw AuthException(LocaleKeys.errorsAuthGoogleNoToken.tr());
    }

    final idToken = body['id_token'] as String?;
    if (idToken == null || idToken.isEmpty) {
      throw AuthException(LocaleKeys.errorsAuthGoogleNoToken.tr());
    }

    return GoogleTokens(
      idToken: idToken,
      accessToken: body['access_token'] as String?,
    );
  }

  /// S256 challenge: the base64url-encoded SHA-256 of the verifier, with
  /// the padding stripped as RFC 7636 requires.
  static String _codeChallengeFor(String verifier) {
    final digest = sha256.convert(utf8.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  /// URL-safe random string for the PKCE verifier and the state nonce.
  static String _randomString(int length) {
    const alphabet =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => alphabet[random.nextInt(alphabet.length)],
    ).join();
  }
}
