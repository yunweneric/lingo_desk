/// An app as it exists in the signed-in user's cloud workspace.
///
/// Note what is *not* here: `projectPath` and `languageFiles`. Those
/// describe where the translations live on one particular machine, and
/// carrying them across would at best be meaningless and at worst point a
/// second machine's export at a path that means something else there. A
/// pulled app is relinked to a local folder by importing it, not by
/// inheriting someone else's paths.
class CloudApp {
  const CloudApp({
    required this.id,
    required this.name,
    required this.sourceLanguage,
    required this.targetLanguages,
    required this.createdAt,
    required this.updatedAt,
    required this.pushedAt,
    required this.keyCount,
    this.iconImage,
  });

  final String id;
  final String name;
  final String sourceLanguage;
  final List<String> targetLanguages;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// When this copy was last written to the workspace.
  final DateTime pushedAt;

  /// Keys in the pushed copy, so the list can be useful without reading
  /// every chunk.
  final int keyCount;

  final String? iconImage;

  List<String> get allLanguages => [sourceLanguage, ...targetLanguages];
}
