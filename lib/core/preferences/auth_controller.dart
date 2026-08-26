import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../features/auth/domain/entities/auth_user.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../firebase/cloud_availability.dart';

/// The signed-in account, as a [ChangeNotifier] the whole app can watch.
///
/// Mirrors [AppSettingsController]: one instance, registered as a
/// singleton, primed during DI so the first frame already knows whether
/// anyone is signed in. Nothing depends on it being non-null — signing in
/// is optional, and every screen works with [user] null.
class AuthController extends ChangeNotifier {
  AuthController(this._repository);

  final AuthRepository _repository;
  StreamSubscription<AuthUser?>? _subscription;

  AuthUser? _user;

  AuthUser? get user => _user;

  bool get isSignedIn => _user != null;

  /// Whether the cloud surface should be offered at all. False on Linux
  /// and on any build without a configured Firebase project.
  bool get isCloudAvailable => CloudAvailability.isEnabled;

  /// Reads the restored session and starts watching for changes.
  ///
  /// Called with `await` during DI, so the sidebar and the account page
  /// never flash "signed out" before the persisted session loads.
  Future<void> load() async {
    // No availability gate here on purpose. The data source already
    // returns an inert stream and a no-op restore when no project is
    // configured, so repeating the check would only make this class
    // untestable without build-time defines.
    _subscription = _repository.authStateChanges().listen((user) {
      if (_user?.uid == user?.uid && _user?.email == user?.email) {
        return; // Nothing the UI would render differently.
      }
      _user = user;
      notifyListeners();
    });

    // Restores from the stored refresh token. Awaited so the sidebar and
    // the account pane never flash "signed out" and then correct
    // themselves; a revoked token resolves to signed-out here instead.
    await _repository.restore();
    _user = _repository.currentUser;
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
