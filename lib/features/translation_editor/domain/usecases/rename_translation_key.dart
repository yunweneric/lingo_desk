import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../repositories/translation_repository.dart';

class RenameTranslationKeyParams {
  const RenameTranslationKeyParams({
    required this.appId,
    required this.key,
    required this.newKey,
  });

  final String appId;
  final String key;
  final String newKey;
}

/// Renames a translation key, keeping every language's value.
///
/// Without this, correcting a typo in a key means deleting it and adding it
/// back — which throws away every translation attached to it. The values
/// are the expensive part; the name is not.
class RenameTranslationKey
    implements UseCase<void, RenameTranslationKeyParams> {
  RenameTranslationKey(this.repository);

  final TranslationRepository repository;

  @override
  Future<Either<Failure, void>> call(RenameTranslationKeyParams params) {
    return repository.renameKey(params.appId, params.key, params.newKey);
  }
}
