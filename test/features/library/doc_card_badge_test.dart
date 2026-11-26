// Task 22 acceptance: Check corners is optional inside Document view, so
// Library cards never show a nagging "Needs checking" badge even when a page
// has needsCornerCheck=true.
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/library/doc_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';
import 'library_support.dart';

Future<void> _pumpCard(
  WidgetTester tester, {
  required String lang,
  required double scale,
  double cardWidth = 164,
}) async {
  setWindow(tester, width: 360);
  await tester.pumpWidget(
    testApp(
      lang: lang,
      textScale: scale,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: cardWidth,
            child: DocCard(
              doc: doc('c1', date: ms(2025, 8, 1), needsCheck: true),
              basis: DateBasis.documentDate,
              peekThumbnail: (_) => null,
              loadThumbnail: (_) async => null,
              onTap: () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('DocCard hides Needs checking badge in en and tl at 1.0x–2.0x', (
    tester,
  ) async {
    for (final lang in ['en', 'tl']) {
      for (final scale in [1.0, 1.3, 2.0]) {
        await _pumpCard(tester, lang: lang, scale: scale);
        expect(tester.takeException(), isNull);
        expect(find.text('Needs checking'), findsNothing);
        expect(find.text('Kailangang suriin'), findsNothing);
      }
    }
  });
}
