import 'package:dockeeper/features/common/labeled_input.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';

void main() {
  bool learning(WidgetTester tester, int index) => tester
      .widget<TextField>(find.byType(TextField).at(index))
      .enableIMEPersonalizedLearning;

  testWidgets('password and code inputs stop the keyboard from learning', (
    tester,
  ) async {
    final c = TextEditingController();
    addTearDown(c.dispose);
    await pumpScreen(
      tester,
      Scaffold(
        body: Column(
          children: [
            LabeledInput(label: 'Password', controller: c, obscure: true),
            LabeledInput(label: 'Code', controller: c, plainText: true),
            LabeledInput(label: 'Plain', controller: c),
          ],
        ),
      ),
    );
    expect(learning(tester, 0), isFalse);
    expect(learning(tester, 1), isFalse);
    expect(learning(tester, 2), isTrue);
  });

  testWidgets('18a: incognito stops learning but keeps suggestions and autocorrect', (
    tester,
  ) async {
    final c = TextEditingController();
    addTearDown(c.dispose);
    await pumpScreen(
      tester,
      Scaffold(
        body: Column(
          children: [
            LabeledInput(label: 'Source', controller: c, incognito: true),
            LabeledInput(label: 'Plain', controller: c),
            LabeledInput(label: 'Code', controller: c, plainText: true),
          ],
        ),
      ),
    );
    final incognito = tester.widget<TextField>(find.byType(TextField).at(0));
    expect(incognito.enableIMEPersonalizedLearning, isFalse);
    expect(incognito.enableSuggestions, isTrue);
    expect(incognito.autocorrect, isTrue);
    expect(learning(tester, 1), isTrue);
    expect(learning(tester, 2), isFalse);
  });
}
