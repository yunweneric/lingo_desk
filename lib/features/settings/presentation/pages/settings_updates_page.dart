import 'package:flutter/material.dart';

import '../../../../core/localization/export.dart';
import '../widgets/settings_updates_card.dart';
import 'settings_pane.dart';

/// Whether a newer LingoDesk has been published on GitHub.
///
/// The bloc behind this lives above the router and checks at launch, so
/// opening the pane shows what is already known rather than spending
/// another of GitHub's unauthenticated requests. The button here is how you
/// ask again.
class SettingsUpdatesPage extends StatelessWidget {
  const SettingsUpdatesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsPane(
      title: LocaleKeys.navUpdates.tr(),
      builder: (context) => const SettingsUpdatesCard(),
    );
  }
}
