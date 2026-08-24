import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../repositories/project_sync_repository.dart';

class RecordSyncBaselineParams {
  const RecordSyncBaselineParams({
    required this.appId,
    required this.rootPath,
    required this.languages,
    required this.filesByLanguage,
  });

  final String appId;
  final String rootPath;

  /// The languages this write covers. Anything outside it keeps whatever
  /// the previous baseline knew.
  final Set<String> languages;

  /// `language -> {key: value}`, the shape both the importer and the
  /// exporter already work in.
  final Map<String, Map<String, String>> filesByLanguage;
}

/// Records the state the project folder is now known to be in, without
/// touching a single translation.
///
/// Called at the two moments the two sides are provably identical: right
/// after an import reads the folder, and right after a save writes it. Get
/// this wrong and the next sync invents differences that were never there,
/// so it is deliberately a separate, explicit step rather than a side
/// effect buried in either flow.
class RecordSyncBaseline implements UseCase<void, RecordSyncBaselineParams> {
  RecordSyncBaseline(this.repository);

  final ProjectSyncRepository repository;

  @override
  Future<Either<Failure, void>> call(RecordSyncBaselineParams params) {
    if (params.rootPath.trim().isEmpty || params.languages.isEmpty) {
      // Nothing was read from or written to a folder — a hand-picked
      // import. There is no disk state to remember.
      return Future.value(const Right(null));
    }

    // Transpose `language -> key -> value` into the `key -> language ->
    // value` shape the differ and the snapshot store both speak.
    final entries = <String, Map<String, String>>{};
    params.filesByLanguage.forEach((language, translations) {
      if (!params.languages.contains(language)) {
        return;
      }
      translations.forEach((key, value) {
        entries.putIfAbsent(key, () => {})[language] = value;
      });
    });

    return repository.recordBaseline(
      appId: params.appId,
      diskEntries: entries,
      languages: params.languages,
      rootPath: params.rootPath,
    );
  }
}
