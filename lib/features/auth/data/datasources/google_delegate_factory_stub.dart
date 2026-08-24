import 'package:http/http.dart' as http;

import 'google_auth_delegate.dart';

/// Web has no `dart:io`, so it cannot host the loopback redirect the
/// installed-app flow needs. Google sign-in reports itself unavailable
/// there and the button is not drawn; email and password still work.
GoogleAuthDelegate createGoogleAuthDelegate(http.Client client) =>
    const UnsupportedGoogleAuthDelegate();
