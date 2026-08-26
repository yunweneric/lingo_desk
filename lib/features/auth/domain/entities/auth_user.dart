/// The signed-in account, reduced to what LingoDesk actually uses.
///
/// Deliberately not a `firebase_auth.User`: the domain layer stays free of
/// the plugin, and the UI cannot accidentally reach for a token or a
/// reload method from inside a widget.
class AuthUser {
  const AuthUser({
    required this.uid,
    required this.email,
    this.displayName,
    this.photoUrl,
    this.isEmailVerified = false,
  });

  final String uid;
  final String email;
  final String? displayName;
  final String? photoUrl;
  final bool isEmailVerified;

  /// Name to show, falling back to the part of the email before the `@`
  /// so the sidebar never renders an empty label.
  String get label {
    final name = displayName?.trim() ?? '';
    if (name.isNotEmpty) {
      return name;
    }
    final at = email.indexOf('@');
    return at > 0 ? email.substring(0, at) : email;
  }

  /// Up to two uppercase letters for the avatar tile.
  ///
  /// Splits on punctuation as well as spaces, because the fallback for a
  /// missing display name is the local part of an email — `ada.lovelace`
  /// should read as AL, not AD.
  String get initials {
    final words = label
        .trim()
        .split(RegExp(r'[\s._-]+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) {
      return '?';
    }
    if (words.length == 1) {
      final word = words.first;
      return word.substring(0, word.length >= 2 ? 2 : 1).toUpperCase();
    }
    return (words[0].substring(0, 1) + words[1].substring(0, 1)).toUpperCase();
  }
}
