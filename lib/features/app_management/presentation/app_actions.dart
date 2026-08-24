import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/injection_container.dart';
import '../../../core/firebase/cloud_availability.dart';
import '../../../core/preferences/auth_controller.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/lingo_desk_theme.dart';
import '../../../core/theme/lingo_desk_tokens.dart';
import '../../app_settings/presentation/widgets/create_app_dialog.dart';
import '../domain/entities/app_overview.dart';
import 'bloc/app_management_bloc.dart';
import 'bloc/app_management_event.dart';
import '../../../core/localization/export.dart';

/// Navigation and dialog helpers shared by the shell sidebar, the apps
/// table and the dashboard. They all read the shell-scoped
/// [AppManagementBloc], so any caller must sit below [AppShell].
Future<void> openCreateApp(BuildContext context) async {
  final app = await CreateAppDialog.show(context);
  if (app == null || !context.mounted) {
    return;
  }

  // Offer to import files right away; the stats refresh via the page's
  // RouteAware.didPopNext when the dialogs close.
  final uploadNow = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(
        LocaleKeys.appsCreatedTitle.tr(namedArgs: {'name': app.name}),
      ),
      content: Text(LocaleKeys.appsCreatedBody.tr()),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(LocaleKeys.appsCreatedLater.tr()),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(LocaleKeys.appsCreatedUpload.tr()),
        ),
      ],
    ),
  );

  if (uploadNow == true && context.mounted) {
    context.push(AppRoutes.fileUpload(app.id), extra: app);
  }
}

/// Opens the project import page, which creates the app from a scanned
/// folder rather than asking for an app up front.
void openImportProject(BuildContext context) {
  context.push(AppRoutes.importProject);
}

void openAppSettings(BuildContext context, AppOverview overview) {
  context.push(AppRoutes.appSettings(overview.app.id), extra: overview.app);
}

void openFileUpload(BuildContext context, AppOverview overview) {
  context.push(AppRoutes.fileUpload(overview.app.id), extra: overview.app);
}

void openEditor(BuildContext context, AppOverview overview) {
  context.push(AppRoutes.editor(overview.app.id));
}

/// Opens the sync review for an app linked to a project folder.
///
/// Only meaningful when the app has one: an app built from hand-picked
/// files has nothing to reconcile against, so callers gate on
/// [App.hasProject].
void openProjectSync(BuildContext context, AppOverview overview) {
  context.push(AppRoutes.projectSync(overview.app.id));
}

/// Whether the cloud entries are worth showing in a menu at all.
///
/// False on Linux, on a build with no Firebase project, and while nobody
/// is signed in — the menu simply does not carry them rather than
/// offering an action that would only report why it cannot run.
bool canUseCloud() =>
    CloudAvailability.isEnabled && getIt<AuthController>().isSignedIn;

/// Pushes one app to the signed-in user's workspace and reports the
/// outcome from the cloud page, which owns that bloc.
void openCloudWorkspace(BuildContext context) {
  context.go(AppRoutes.settingsCloud);
}

Future<void> confirmDeleteApp(
  BuildContext context,
  AppOverview overview,
) async {
  final bloc = context.read<AppManagementBloc>();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(
        LocaleKeys.appsDeleteTitle.tr(namedArgs: {'name': overview.app.name}),
      ),
      content: Text(LocaleKeys.appsDeleteBody.tr()),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(LocaleKeys.commonCancel.tr()),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: LingoDeskColors.error),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(LocaleKeys.commonDelete.tr()),
        ),
      ],
    ),
  );
  if (confirmed ?? false) {
    bloc.add(DeleteAppEvent(overview.app.id));
  }
}

/// Derived status of an app for the apps table. Takes [tokens] rather
/// than a context so the "New" badge follows the active theme variant.
({String label, Color color}) appStatusOf(
  AppOverview overview,
  LingoDeskTokens tokens,
) {
  if (overview.keyCount == 0) {
    return (label: LocaleKeys.appsStatusNew.tr(), color: tokens.accent);
  }
  if (overview.isComplete) {
    return (
      label: LocaleKeys.appsStatusComplete.tr(),
      color: LingoDeskColors.complete,
    );
  }
  return (
    label: LocaleKeys.appsStatusMissing.tr(),
    color: LingoDeskColors.warning,
  );
}
