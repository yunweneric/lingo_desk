import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'di/injection_container.dart';
import 'localization/export.dart';
import 'preferences/app_settings_controller.dart';
import 'router/app_router.dart';
import 'theme/lingo_desk_theme.dart';
import 'updates/export.dart';
import 'widgets/lingo_desk_toast.dart';

/// Root application widget
///
/// Configures the MaterialApp with theme, go_router routing (fade
/// transitions), and global settings. Theme mode, UI language, and
/// onboarding completion are persisted via [AppSettingsController].
class LingoDeskApp extends StatefulWidget {
  const LingoDeskApp({super.key});

  @override
  State<LingoDeskApp> createState() => _LingoDeskAppState();
}

class _LingoDeskAppState extends State<LingoDeskApp> {
  late final AppSettingsController _settings;
  late final GoRouter _router;
  late final UpdateBloc _updates;

  @override
  void initState() {
    super.initState();
    _settings = getIt<AppSettingsController>();
    _router = buildAppRouter(_settings);
    // Owned here rather than by the service locator: the bloc runs a
    // periodic check, and a timer wants a lifetime that ends with the widget
    // that started it. The check itself runs at launch whether or not anyone
    // opens Settings — the service still holds it to one a day, so this is a
    // wake-up rather than a request.
    _updates = UpdateBloc(getIt<UpdateService>())..add(const CheckForUpdates());
  }

  @override
  void dispose() {
    _updates.close();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider<UpdateBloc>.value(
      value: _updates,
      child: _buildApp(context),
    );
  }

  Widget _buildApp(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        final palette = _settings.themeVariant.palette;
        return MaterialApp.router(
          title: 'LingoDesk',
          debugShowCheckedModeBanner: false,
          theme: LingoDeskTheme.light(palette),
          darkTheme: LingoDeskTheme.dark(palette),
          themeMode: _settings.themeMode,
          locale: AppLocalization.localeOf(context),
          supportedLocales: AppLocalization.supportedLocalesOf(context),
          localizationsDelegates: AppLocalization.delegatesOf(context),
          routerConfig: _router,
          // Above the router, so a toast survives the navigation that
          // often triggers it and paints over dialogs.
          //
          // Text scaling is capped on the way in: the grids and tables are
          // laid out in real pixels, and a 2x accessibility scale turns a
          // row of columns into a row of overflows. 1.4 is generous enough
          // to be worth having and small enough to still fit.
          builder: (context, child) => MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.4,
            child: LingoDeskToastHost(
              // Inside the host, because that is what the announcement
              // needs to reach, and above the router so the toast survives
              // the navigation its own action performs.
              child: _UpdateAnnouncer(
                router: _router,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Says once, and only once, that a new version has arrived.
///
/// Only the arrival is announced. The download, the check and the install
/// all have a visible home in Settings → Updates, and a toast for each step
/// would narrate a process the user is already watching.
class _UpdateAnnouncer extends StatelessWidget {
  const _UpdateAnnouncer({required this.router, required this.child});

  /// The router itself rather than `context.go`: this sits in
  /// `MaterialApp.router`'s builder, which is above the delegate that
  /// publishes the router to the tree, so there is nothing there to look up.
  final GoRouter router;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BlocListener<UpdateBloc, UpdateState>(
      listenWhen: (previous, current) =>
          current.status == UpdateStatus.available &&
          previous.status != UpdateStatus.available,
      listener: (context, state) {
        final release = state.release;
        if (release == null) {
          return;
        }
        context.showInfoToast(
          LocaleKeys.settingsUpdatesToastMessage.tr(
            namedArgs: {'version': release.version.display},
          ),
          title: LocaleKeys.settingsUpdatesToastTitle.tr(),
          // Stays until it is acted on or dismissed: an update is worth
          // more than the four seconds an ordinary notice gets.
          duration: const Duration(seconds: 12),
          actionLabel: LocaleKeys.settingsUpdatesToastAction.tr(),
          onAction: () => router.go(AppRoutes.settingsUpdates),
        );
      },
      child: child,
    );
  }
}
