import 'package:dockeeper/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('shell shows the English app name by default', (tester) async {
    await tester.pumpWidget(const DocKeeperApp(locale: Locale('en')));
    await tester.pumpAndSettle();
    expect(find.text('Document Keeper'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shell works in Tagalog (tl) without exceptions', (tester) async {
    await tester.pumpWidget(const DocKeeperApp(locale: Locale('tl')));
    await tester.pumpAndSettle();
    expect(find.text('Taga-ingat ng Dokumento'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final context = tester.element(find.byType(Scaffold));
    // Material and Widgets localizations must resolve for tl.
    expect(MaterialLocalizations.of(context).okButtonLabel, isNotEmpty);
    expect(Localizations.localeOf(context).languageCode, 'tl');
  });
}
