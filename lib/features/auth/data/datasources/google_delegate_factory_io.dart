import 'package:http/http.dart' as http;

import 'google_auth_delegate.dart';
import 'loopback_google_auth_delegate.dart';

/// Every platform with a filesystem and sockets runs the same loopback
/// OAuth flow — macOS, Windows, Linux, Android and iOS.
///
/// There used to be two delegates here, because `google_sign_in` covered
/// some platforms and not others. Dropping the plugin removed that split:
/// one flow, one code path, nothing native to configure.
GoogleAuthDelegate createGoogleAuthDelegate(http.Client client) =>
    LoopbackGoogleAuthDelegate(client: client);
