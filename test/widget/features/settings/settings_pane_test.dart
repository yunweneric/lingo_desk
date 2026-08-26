import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lingo_desk/core/di/injection_container.dart' as di;
import 'package:lingo_desk/features/ai_translation/presentation/pages/ai_providers_page.dart';
import 'package:lingo_desk/core/localization/export.dart';
import 'package:lingo_desk/core/router/app_router.dart';
import 'package:lingo_desk/core/theme/lingo_desk_palette.dart';
import 'package:lingo_desk/core/theme/lingo_desk_theme.dart';
import 'package:lingo_desk/core/widgets/app_shell.dart';
import 'package:lingo_desk/features/settings/presentation/pages/settings_pane.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The settings chassis picks its layout from the window, so the choice
/// itself is worth pinning: a rail that appeared on a phone would eat the
/// content, and a row that stayed on a desktop would be the sideways scan
/// the rail exists to remove.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    // Onboarding is enforced by a router redirect, so without this every
    // route under test lands on the onboarding page instead.
    SharedPreferences.setMockInitialValues({
      'lingo_desk_onboarding_complete': true,
    });
    await AppLocalization.ensureInitialized();
    await di.reset();
    await di.init();
  });

  tearDown(() async => di.reset());

  Future<void> pumpAt(WidgetTester tester, Size size) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // Routed for real: the rail reads the current location to decide
    // which pane is selected.
    final router = GoRouter(
      initialLocation: '/settings-probe',
      routes: [
        GoRoute(
          path: '/settings-probe',
          builder: (context, state) => SettingsPane(
            title: 'Probe',
            builder: (context) => const Text('PANE BODY'),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      AppLocalization.wrap(
        startLocale: const Locale('en'),
        child: MaterialApp.router(
          routerConfig: router,
          theme: LingoDeskTheme.light(
            LingoDeskThemeVariant.values.first.palette,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('a desktop window puts the panes in a vertical rail', (
    tester,
  ) async {
    await pumpAt(tester, const Size(1400, 900));

    expect(find.byType(SettingsPaneRail), findsOneWidget);
    expect(
      find.byType(SettingsPaneSwitcher),
      findsNothing,
      reason: 'the horizontal row is the phone fallback',
    );
    expect(find.text('PANE BODY'), findsOneWidget);
  });

  testWidgets('the body sits to the right of the rail', (tester) async {
    await pumpAt(tester, const Size(1400, 900));

    final rail = tester.getTopLeft(find.byType(SettingsPaneRail));
    final body = tester.getTopLeft(find.text('PANE BODY'));

    expect(
      body.dx,
      greaterThan(rail.dx),
      reason: 'content must start after the rail begins',
    );
    expect(
      tester.getSize(find.byType(SettingsPaneRail)).width,
      SettingsPaneRail.width,
    );
  });

  testWidgets('every pane is reachable from the rail', (tester) async {
    await pumpAt(tester, const Size(1400, 900));

    // One row per pane, so nothing is hidden behind a scroll on a window
    // this size.
    for (final pane in kSettingsPanes) {
      expect(
        find.text(pane.labelKey.tr()),
        findsOneWidget,
        reason: pane.labelKey,
      );
    }
  });

  testWidgets('a phone keeps the horizontal row instead', (tester) async {
    await pumpAt(tester, const Size(420, 800));

    expect(find.byType(SettingsPaneSwitcher), findsOneWidget);
    expect(
      find.byType(SettingsPaneRail),
      findsNothing,
      reason: 'a rail would take width a phone has not got',
    );
    expect(find.text('PANE BODY'), findsOneWidget);
  });

  group('AI providers uses the shared chassis', () {
    /// Rendered through a router so the rail can read the location, but
    /// without the rest of the app: what is being pinned is that this page
    /// is built on [SettingsPane] at all. It used to roll its own chrome
    /// and drop the settings navigation the moment you arrived.
    Future<void> pumpAiProviders(WidgetTester tester, Size size) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final router = GoRouter(
        initialLocation: AppRoutes.aiProviders,
        routes: [
          GoRoute(
            path: AppRoutes.aiProviders,
            builder: (context, state) => const AiProvidersPage(),
          ),
        ],
      );

      await tester.pumpWidget(
        AppLocalization.wrap(
          startLocale: const Locale('en'),
          child: MaterialApp.router(
            routerConfig: router,
            theme: LingoDeskTheme.light(
              LingoDeskThemeVariant.values.first.palette,
            ),
          ),
        ),
      );
      // Long enough for the staggered entrance animations to finish, so
      // nothing is left pending when the test ends.
      await tester.pump(const Duration(seconds: 2));
    }

    testWidgets('it keeps the rail on a desktop window', (tester) async {
      await pumpAiProviders(tester, const Size(1400, 900));

      expect(find.byType(SettingsPane), findsOneWidget);
      expect(find.byType(SettingsPaneRail), findsOneWidget);
    });

    testWidgets('its own header action survives the move', (tester) async {
      await pumpAiProviders(tester, const Size(1400, 900));

      // byType matches the exact runtime type and FilledButton.icon builds
      // a private subclass, so the predicate form is what finds it.
      expect(
        find.byWidgetPredicate((w) => w is FilledButton),
        findsWidgets,
        reason: 'the Add key button must still be in the header',
      );
    });

    testWidgets('a phone still gets the horizontal row', (tester) async {
      await pumpAiProviders(tester, const Size(420, 800));

      expect(find.byType(SettingsPaneSwitcher), findsOneWidget);
      expect(find.byType(SettingsPaneRail), findsNothing);
    });
  });
}
