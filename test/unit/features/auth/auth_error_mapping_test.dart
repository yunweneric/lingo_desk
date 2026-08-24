import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingo_desk/core/errors/exceptions.dart';
import 'package:lingo_desk/core/localization/export.dart';
import 'package:lingo_desk/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:lingo_desk/features/auth/data/datasources/auth_session_store.dart';
import 'package:lingo_desk/features/auth/data/datasources/google_auth_delegate.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Identity Toolkit answers failures with a bare code like `EMAIL_EXISTS`.
/// Showing that to a user is useless, so the data source maps each one to
/// something actionable — these lock that mapping in.
///
/// Every request is served by a stub client, so nothing here touches the
/// network or a real project. Assertions compare *translation keys* rather
/// than rendered text: outside a widget tree `.tr()` returns the key, and
/// keys are the stable thing anyway — the English wording can change
/// without these needing an edit.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AuthSessionStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppLocalization.ensureInitialized();
    store = AuthSessionStore(
      secureStorage: AuthSessionStore.defaultSecureStorage,
      preferences: await SharedPreferences.getInstance(),
    );
  });

  /// A data source whose every call fails with [code].
  AuthRemoteDataSource failingWith(String code, {int status = 400}) {
    return AuthRemoteDataSourceImpl(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'error': {'code': status, 'message': code},
          }),
          status,
        ),
      ),
      sessionStore: store,
      googleDelegate: const UnsupportedGoogleAuthDelegate(),
      cloudEnabled: () => true,
    );
  }

  Future<String> messageFor(String code) async {
    try {
      await failingWith(
        code,
      ).signInWithEmail(email: 'a@b.co', password: 'secret');
      fail('expected $code to throw');
    } on AuthException catch (e) {
      return e.message;
    }
  }

  group('error codes become messages a user can act on', () {
    test('a wrong password does not leak which half was wrong', () async {
      // All three mean "those credentials did not work", and saying which
      // one failed would tell an attacker whether the account exists.
      final wrong = await messageFor('INVALID_PASSWORD');
      expect(wrong, isNotEmpty);
      expect(await messageFor('EMAIL_NOT_FOUND'), wrong);
      expect(await messageFor('INVALID_LOGIN_CREDENTIALS'), wrong);
    });

    test('a taken email is distinct from a wrong password', () async {
      expect(
        await messageFor('EMAIL_EXISTS'),
        isNot(await messageFor('INVALID_PASSWORD')),
      );
    });

    test('a project with the provider switched off says so', () async {
      // CONFIGURATION_NOT_FOUND is what a brand-new project returns before
      // Authentication has ever been opened, and it is the first error
      // anyone hits. Falling through to the generic branch would leave
      // them staring at a raw code.
      final expected = await messageFor('OPERATION_NOT_ALLOWED');
      expect(await messageFor('CONFIGURATION_NOT_FOUND'), expected);
      expect(await messageFor('ADMIN_ONLY_OPERATION'), expected);
      expect(expected, isNot(contains('CONFIGURATION_NOT_FOUND')));
      expect(expected, isNot(await messageFor('INVALID_PASSWORD')));
    });

    test('an expired session is distinct from bad credentials', () async {
      final expired = await messageFor('TOKEN_EXPIRED');
      expect(await messageFor('INVALID_REFRESH_TOKEN'), expired);
      expect(expired, isNot(await messageFor('INVALID_PASSWORD')));
    });

    test('detail appended after a colon is still matched', () async {
      // Firebase returns "WEAK_PASSWORD : Password should be at least 6
      // characters", so the mapping has to split before comparing.
      expect(
        await messageFor('WEAK_PASSWORD : Password should be at least 6'),
        await messageFor('WEAK_PASSWORD'),
      );
    });

    test('the remaining codes are covered individually', () async {
      for (final code in [
        'INVALID_EMAIL',
        'USER_DISABLED',
        'TOO_MANY_ATTEMPTS_TRY_LATER',
      ]) {
        final message = await messageFor(code);
        expect(message, isNotEmpty, reason: code);
        expect(message, isNot(contains(code)), reason: '$code leaked raw');
      }
    });

    test('an unknown code falls through to the generic message', () async {
      final generic = await messageFor('SOMETHING_NOBODY_HAS_SEEN');
      expect(generic, isNotEmpty);
      // Distinct from every code that has its own branch, so a new
      // Firebase error cannot silently masquerade as a known one.
      for (final known in [
        'EMAIL_EXISTS',
        'INVALID_PASSWORD',
        'WEAK_PASSWORD',
        'USER_DISABLED',
        'TOKEN_EXPIRED',
        'OPERATION_NOT_ALLOWED',
      ]) {
        expect(generic, isNot(await messageFor(known)), reason: known);
      }
    });
  });

  group('transport failures', () {
    test('a dropped connection reads as a network problem', () async {
      final source = AuthRemoteDataSourceImpl(
        client: MockClient((_) async => throw const SocketishFailure()),
        sessionStore: store,
        googleDelegate: const UnsupportedGoogleAuthDelegate(),
        cloudEnabled: () => true,
      );

      await expectLater(
        source.signInWithEmail(email: 'a@b.co', password: 'x'),
        throwsA(isA<AuthException>()),
      );
    });

    test('a non-JSON body does not crash the mapper', () async {
      final source = AuthRemoteDataSourceImpl(
        client: MockClient((_) async => http.Response('<html>502', 502)),
        sessionStore: store,
        googleDelegate: const UnsupportedGoogleAuthDelegate(),
        cloudEnabled: () => true,
      );

      await expectLater(
        source.signInWithEmail(email: 'a@b.co', password: 'x'),
        throwsA(isA<AuthException>()),
      );
    });
  });

  group('Google', () {
    test('an unavailable delegate refuses before any request', () async {
      final source = AuthRemoteDataSourceImpl(
        client: MockClient((_) async => fail('must not reach the wire')),
        sessionStore: store,
        googleDelegate: const UnsupportedGoogleAuthDelegate(),
        cloudEnabled: () => true,
      );

      await expectLater(
        source.signInWithGoogle(),
        throwsA(isA<AuthException>()),
      );
    });
  });

  group('session', () {
    test('nobody signed in means no token, not an exception', () async {
      final source = failingWith('IGNORED');
      expect(await source.idToken(), isNull);
      expect(source.currentUser, isNull);
    });
  });
}

/// Stands in for the socket errors `http` throws, which are platform types.
class SocketishFailure implements Exception {
  const SocketishFailure();
}
