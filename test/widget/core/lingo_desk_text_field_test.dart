import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_desk/core/theme/lingo_desk_palette.dart';
import 'package:lingo_desk/core/theme/lingo_desk_theme.dart';
import 'package:lingo_desk/core/widgets/lingo_desk_text_field.dart';

/// Regression cover for a field rendering somebody else's controller.
///
/// Flutter reuses a State object whenever the (type, key) at a position
/// still match. A form that reveals an extra input shifts every field
/// below it by one, so un-keyed fields get handed a different widget —
/// and a State that captured its controller once keeps the old one. The
/// visible symptom was typing in the email box appearing in the password
/// box.
void main() {
  Widget host(Widget child) => MaterialApp(
    theme: LingoDeskTheme.light(LingoDeskThemeVariant.values.first.palette),
    home: Scaffold(body: child),
  );

  group('controller binding survives the list changing shape', () {
    testWidgets('an inserted field does not rebind the ones below it', (
      tester,
    ) async {
      final email = TextEditingController();
      final password = TextEditingController();

      Widget form({required bool showExtra}) => host(
        Column(
          children: [
            if (showExtra) const LingoDeskTextField(label: 'Display name'),
            LingoDeskTextField(controller: email, label: 'Email'),
            LingoDeskTextField(controller: password, label: 'Password'),
          ],
        ),
      );

      await tester.pumpWidget(form(showExtra: false));
      // Reveal the extra field, exactly as switching to sign-up does.
      await tester.pumpWidget(form(showExtra: true));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(1), 'someone');
      await tester.pump();

      expect(email.text, 'someone');
      expect(
        password.text,
        isEmpty,
        reason: 'typing in email must not reach the password controller',
      );
    });

    testWidgets('each field renders its own controller after the change', (
      tester,
    ) async {
      final a = TextEditingController(text: 'AAA');
      final b = TextEditingController(text: 'BBB');

      Widget form({required bool showExtra}) => host(
        Column(
          children: [
            if (showExtra) const LingoDeskTextField(label: 'Extra'),
            LingoDeskTextField(controller: a, label: 'A'),
            LingoDeskTextField(controller: b, label: 'B'),
          ],
        ),
      );

      await tester.pumpWidget(form(showExtra: false));
      await tester.pumpWidget(form(showExtra: true));
      await tester.pumpAndSettle();

      final fields = tester.widgetList<TextField>(find.byType(TextField));
      expect(
        fields.map((f) => f.controller?.text),
        // The revealed field has no caller controller, so it gets its own
        // empty one; A and B must still be themselves.
        ['', 'AAA', 'BBB'],
        reason: 'the revealed field owns its own, then A then B',
      );
    });

    testWidgets('swapping the controller outright is honoured', (tester) async {
      final first = TextEditingController(text: 'first');
      final second = TextEditingController(text: 'second');

      await tester.pumpWidget(
        host(LingoDeskTextField(controller: first, label: 'x')),
      );
      await tester.pumpWidget(
        host(LingoDeskTextField(controller: second, label: 'x')),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        'second',
      );
    });
  });

  group('ownership', () {
    testWidgets('a caller-owned controller outlives the field', (tester) async {
      // Disposing a controller the caller still holds would throw the next
      // time they touched it.
      final controller = TextEditingController(text: 'kept');

      await tester.pumpWidget(
        host(LingoDeskTextField(controller: controller, label: 'x')),
      );
      await tester.pumpWidget(host(const SizedBox()));
      await tester.pumpAndSettle();

      expect(controller.text, 'kept');
      controller.dispose();
    });

    testWidgets('a field with no controller still accepts text', (
      tester,
    ) async {
      await tester.pumpWidget(host(const LingoDeskTextField(label: 'x')));
      await tester.enterText(find.byType(TextField), 'typed');
      await tester.pump();

      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        'typed',
      );
    });
  });
}
