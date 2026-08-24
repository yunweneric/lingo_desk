import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../repositories/translation_repository.dart';

class ReplaceInTranslationsParams {
  const ReplaceInTranslationsParams({
    required this.appId,
    required this.find,
    required this.replaceWith,
    required this.languages,
    this.matchCase = true,
  });

  final String appId;
  final String find;
  final String replaceWith;

  /// Which locale columns to touch. Scoping this matters: renaming a
  /// product across every language at once is the point, but so is fixing
  /// one language's terminology without disturbing the others.
  final List<String> languages;

  final bool matchCase;
}

/// Replaces text across many translations at once, returning how many
/// cells changed.
class ReplaceInTranslations
    implements UseCase<int, ReplaceInTranslationsParams> {
  ReplaceInTranslations(this.repository);

  final TranslationRepository repository;

  @override
  Future<Either<Failure, int>> call(ReplaceInTranslationsParams params) {
    return repository.replaceInValues(
      appId: params.appId,
      find: params.find,
      replaceWith: params.replaceWith,
      languages: params.languages,
      matchCase: params.matchCase,
    );
  }
}
