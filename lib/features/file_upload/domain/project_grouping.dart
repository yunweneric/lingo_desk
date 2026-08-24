import '../data/datasources/scanned_project_data.dart';
import 'entities/scanned_project.dart';
import 'translation_grouping.dart';
import 'usecases/parse_translation_file.dart';

/// Turns the raw output of a folder walk into one group per language.
///
/// Shared by the import (which scans a folder the user just picked) and by
/// project sync (which re-scans the folder an app is already linked to), so
/// both read a project exactly the same way. A drift between them would
/// show up as phantom differences the moment a project used locale folders
/// or split a language across several files.
Future<ScannedProject> groupScannedProject(
  ScannedProjectData data,
  ParseTranslationFile parse, {
  List<ScannedLanguageGroup>? existing,
}) async {
  final grouper = TranslationGrouper(parse);
  if (existing != null) {
    grouper.seed(existing);
  }

  for (final file in data.files) {
    await grouper.add(
      GroupingCandidate(
        displayPath: file.relativePath,
        fileName: file.fileName,
        parentDirName: file.parentDirName,
        content: file.content,
      ),
    );
  }

  return ScannedProject(
    rootPath: data.rootPath,
    projectName: data.projectName,
    groups: grouper.groups,
    skipped: grouper.skipped,
  );
}
