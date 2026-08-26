import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_desk/core/di/injection_container.dart' as di;
import 'package:lingo_desk/core/di/injection_container.dart' show getIt;
import 'package:lingo_desk/core/errors/failures.dart';
import 'package:lingo_desk/core/localization/export.dart';
import 'package:lingo_desk/core/preferences/auth_controller.dart';
import 'package:lingo_desk/core/theme/lingo_desk_palette.dart';
import 'package:lingo_desk/core/theme/lingo_desk_theme.dart';
import 'package:lingo_desk/core/widgets/app_shell.dart';
import 'package:lingo_desk/features/auth/domain/entities/auth_user.dart';
import 'package:lingo_desk/features/auth/domain/repositories/auth_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The sidebar footer is the only place the app states who it thinks you
/// are, so once an account exists it has to follow that rather than the
/// local profile.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeAuthRepository repository;
  late AuthController controller;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppLocalization.ensureInitialized();
    await di.reset();
    await di.init();

    // Swap in a controller over a stream this test can push to, so the
    // real listening path is exercised rather than a test-only setter.
    repository = _FakeAuthRepository();
    controller = AuthController(repository);
    await controller.load();
    getIt.unregister<AuthController>();
    getIt.registerLazySingleton<AuthController>(() => controller);
  });

  tearDown(() async {
    await repository.dispose();
    await di.reset();
  });

  Future<void> pumpShell(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // Wrapped exactly as the app does: without the localization scope
    // `.tr()` hands back raw keys and every text assertion is meaningless.
    await tester.pumpWidget(
      AppLocalization.wrap(
        startLocale: const Locale('en'),
        child: MaterialApp(
          theme: LingoDeskTheme.light(
            LingoDeskThemeVariant.values.first.palette,
          ),
          home: const AppShell(location: '/', child: SizedBox()),
        ),
      ),
    );
    // Fixed pumps rather than pumpAndSettle: the shell animates
    // continuously, so settling never completes.
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('signed out, it names the local workspace', (tester) async {
    await pumpShell(tester);

    // Asserted on the literal profile name, not the translated subtitle:
    // easy_localization loads its assets asynchronously, so a key-backed
    // string is timing-dependent in a widget test while this is not.
    expect(find.text('Local workspace'), findsOneWidget);
  });

  testWidgets('it follows a sign-in without an outside rebuild', (
    tester,
  ) async {
    await pumpShell(tester);
    expect(find.text('Local workspace'), findsOneWidget);

    repository.emit(
      const AuthUser(
        uid: 'u1',
        email: 'ada@example.com',
        displayName: 'Ada Lovelace',
      ),
    );
    // The controller hears about this on a microtask, so give the frame a
    // moment rather than racing it.
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('ada@example.com'), findsOneWidget);
    expect(
      find.text('Local workspace'),
      findsNothing,
      reason: 'the account replaces the local identity',
    );
  });

  testWidgets('with no display name it falls back to the email name', (
    tester,
  ) async {
    await pumpShell(tester);
    repository.emit(const AuthUser(uid: 'u1', email: 'grace@example.com'));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('grace'), findsOneWidget);
    expect(find.text('grace@example.com'), findsOneWidget);
  });

  testWidgets('signing out returns to the local identity', (tester) async {
    await pumpShell(tester);
    repository.emit(const AuthUser(uid: 'u1', email: 'ada@example.com'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('ada@example.com'), findsOneWidget);

    repository.emit(null);
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Local workspace'), findsOneWidget);
    expect(find.text('ada@example.com'), findsNothing);
  });

  group('initials', () {
    test('two words give two letters', () {
      const user = AuthUser(uid: 'u', email: 'x@y.z', displayName: 'Ada L');
      expect(user.initials, 'AL');
    });

    test('a dotted email local part is split, not truncated', () {
      const user = AuthUser(uid: 'u', email: 'ada.lovelace@example.com');
      expect(user.initials, 'AL');
    });

    test('one short word still yields something', () {
      const user = AuthUser(uid: 'u', email: 'a@b.co');
      expect(user.initials, 'A');
    });
  });
}

class _FakeAuthRepository implements AuthRepository {
  final _users = StreamController<AuthUser?>.broadcast();
  AuthUser? _current;

  void emit(AuthUser? user) {
    _current = user;
    _users.add(user);
  }

  Future<void> dispose() => _users.close();

  @override
  AuthUser? get currentUser => _current;

  @override
  Stream<AuthUser?> authStateChanges() => _users.stream;

  @override
  Future<String?> idToken() async => null;

  @override
  Future<void> restore() async {}

  @override
  Future<Either<Failure, AuthUser>> signInWithEmail({
    required String email,
    required String password,
  }) async => const Left(AuthFailure(message: 'unused'));

  @override
  Future<Either<Failure, AuthUser>> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async => const Left(AuthFailure(message: 'unused'));

  @override
  Future<Either<Failure, AuthUser>> signInWithGoogle() async =>
      const Left(AuthFailure(message: 'unused'));

  @override
  Future<Either<Failure, void>> sendPasswordReset(String email) async =>
      const Right(null);

  @override
  Future<Either<Failure, void>> signOut() async => const Right(null);
}
