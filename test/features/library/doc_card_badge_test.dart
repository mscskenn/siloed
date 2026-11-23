// Fix round 1: the "Needs checking" badge shows its whole text, wrapping
// onto more lines when it is wider than the picture (never cut off).
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/library/doc_card.dart';
import 'package:flutter/rendering.dart';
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
          // 164 is about one column of the grid at 360 dp.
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

void _expectBadgeWhole(WidgetTester tester, String text) {
  expect(tester.takeException(), isNull);
  final badge = find.text(text);
  expect(badge, findsOneWidget);
  final para = tester.renderObject<RenderParagraph>(badge);
  expect(para.didExceedMaxLines, isFalse);
  // Every line fits: the paragraph is as wide as its laid-out text needs.
  expect(para.size.width, lessThanOrEqualTo(para.constraints.maxWidth));
  final card = tester.getRect(find.byType(DocCard));
  final thumbRect = tester.getRect(
    find
        .descendant(
          of: find.byType(DocCard),
          matching: find.byType(Container),
        )
        .first,
  );
  final r = tester.getRect(badge);
  expect(card.contains(r.topLeft), isTrue);
  expect(card.contains(r.bottomRight), isTrue);
  expect(r.right, lessThanOrEqualTo(thumbRect.right));
}

void main() {
  testWidgets('tl at 1.3x on 360 dp: the badge is whole inside the picture', (
    tester,
  ) async {
    await _pumpCard(tester, lang: 'tl', scale: 1.3);
    _expectBadgeWhole(tester, 'Kailangang suriin');
  });

  testWidgets('en and tl at 2.0x: the badge is whole inside the picture', (
    tester,
  ) async {
    await _pumpCard(tester, lang: 'en', scale: 2.0);
    _expectBadgeWhole(tester, 'Needs checking');
    await _pumpCard(tester, lang: 'tl', scale: 2.0);
    _expectBadgeWhole(tester, 'Kailangang suriin');
  });

  testWidgets('en at 1.0x: the badge stays one line', (tester) async {
    // Wide enough for the text (tests use the wide fallback font).
    await _pumpCard(tester, lang: 'en', scale: 1.0, cardWidth: 320);
    final para = tester.renderObject<RenderParagraph>(
      find.text('Needs checking'),
    );
    final lineHeight = para.getFullHeightForCaret(const TextPosition(offset: 0));
    expect(para.size.height, closeTo(lineHeight, 0.5));
    final box = tester.getRect(
      find.ancestor(
        of: find.text('Needs checking'),
        matching: find.byType(DecoratedBox),
      ).first,
    );
    expect(box.height, closeTo(para.size.height + 8, 0.5));
  });
}
