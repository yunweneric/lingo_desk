import 'package:flutter/material.dart';

import '../../../../core/localization/export.dart';
import '../../../../core/sync/export.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/widgets/workspace_scaffold.dart';

/// Pill naming what happened to a cell, coloured by how much attention it
/// deserves: a conflict is the only one that blocks, so it is the only one
/// in the error hue.
class SyncChangeKindBadge extends StatelessWidget {
  const SyncChangeKindBadge({super.key, required this.kind});

  final EntryChangeKind kind;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final style = LingoDeskStatusStyle.resolve(tokens, statusFor(kind));

    return WorkspaceBadge(label: labelFor(kind), color: style.accent);
  }

  /// The status hue each kind carries, shared with the summary row so the
  /// two never drift apart.
  static LingoDeskStatus statusFor(EntryChangeKind kind) => switch (kind) {
    EntryChangeKind.addedRemotely => LingoDeskStatus.success,
    EntryChangeKind.changedRemotely => LingoDeskStatus.info,
    EntryChangeKind.deletedRemotely => LingoDeskStatus.warning,
    EntryChangeKind.conflict => LingoDeskStatus.error,
  };

  static String labelFor(EntryChangeKind kind) => switch (kind) {
    EntryChangeKind.addedRemotely => LocaleKeys.syncKindAdded.tr(),
    EntryChangeKind.changedRemotely => LocaleKeys.syncKindChanged.tr(),
    EntryChangeKind.deletedRemotely => LocaleKeys.syncKindDeleted.tr(),
    EntryChangeKind.conflict => LocaleKeys.syncKindConflict.tr(),
  };
}
