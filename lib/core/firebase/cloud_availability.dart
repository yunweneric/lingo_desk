import 'package:flutter/foundation.dart';

import 'firebase_config.dart';

/// Whether the cloud layer is usable.
///
/// This used to be a map of which platforms had a Firebase plugin. Going
/// through the REST APIs removed that problem entirely: there is no native
/// SDK to be missing, so **every platform is supported**, Linux included.
/// What is left is the only question that still matters — has anyone
/// supplied a project to talk to.
///
/// LingoDesk is local-first by design: the whole app works with no account
/// and no network, and cloud is a layer on top. That promise only holds if
/// every cloud entry point can be switched off cleanly, which is what this
/// gate is for.
class CloudAvailability {
  const CloudAvailability._();

  /// True everywhere. Kept as a named concept because the UI reads it, and
  /// because "can this platform do cloud at all" is worth being able to
  /// answer in one place if that ever stops being true again.
  static bool get isPlatformSupported => true;

  /// Whether a project is configured, so the cloud surface should appear.
  static bool get isEnabled => FirebaseConfig.isConfigured;

  /// Whether Google sign-in can run here.
  ///
  /// The flow is an installed-app loopback exchange, which needs a local
  /// socket — available on every platform except the web, where there is no
  /// `dart:io`. Web falls back to email and password.
  static bool get canUseGoogleSignIn =>
      !kIsWeb && FirebaseConfig.hasGoogleClient;
}
