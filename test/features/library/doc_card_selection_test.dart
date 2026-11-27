import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/library/doc_card.dart';
import 'package:dockeeper/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';
import 'library_support.dart';

Future<void> _pumpSelectionCard(
  WidgetTester tester, {
  bool? selecting,
  bool? selected,
  VoidCallback? onTap,
  VoidCallback? onLongPress,
}) async {
  setWindow(tester, width: 360);
  await tester.pumpWidget(
    testApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 164,
            child: DocCard(
              doc: doc('c1', date: ms(2025, 8, 1)),
              basis: DateBasis.documentDate,
              peekThumbnail: (_) => null,
              loadThumbnail: (_) async => null,
              onTap: onTap ?? () {},
              onLongPress: onLongPress,
              selecting: selecting ?? false,
              selected: selected ?? false,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Material _cardMaterial(WidgetTester tester) => tester.widget<Material>(
  find.descendant(of: find.byType(DocCard), matching: find.byType(Material)).first,
);

Semantics _cardSemantics(WidgetTester tester) => tester.widget<Semantics>(
  find.descendant(of: find.byType(DocCard), matching: find.byType(Semantics)).first,
);

void main() {
  testWidgets(
    'default DocCard hides selection badge and fires onTap / onLongPress',
    (tester) async {
      var tapped = 0;
      var longPressed = 0;
      setWindow(tester, width: 360);
      await tester.pumpWidget(
        testApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 164,
                child: DocCard(
                  doc: doc('c1', date: ms(2025, 8, 1)),
                  basis: DateBasis.documentDate,
                  peekThumbnail: (_) => null,
                  loadThumbnail: (_) async => null,
                  onTap: () => tapped++,
                  onLongPress: () => longPressed++,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byIcon(Icons.check_rounded), findsNothing);
      expect(find.byType(PositionedDirectional), findsNothing);
      expect(_cardSemantics(tester).properties.selected, isNull);

      await tester.tap(find.byType(DocCard));
      await tester.pump();
      expect(tapped, 1);
      expect(longPressed, 0);

      await tester.longPress(find.byType(DocCard));
      await tester.pump();
      expect(tapped, 1);
      expect(longPressed, 1);
    },
  );

  testWidgets(
    'selecting=true, selected=false shows unselected badge and semantics selected=false',
    (tester) async {
      await _pumpSelectionCard(tester, selecting: true, selected: false);

      expect(find.byIcon(Icons.check_rounded), findsNothing);
      expect(find.byType(PositionedDirectional), findsOneWidget);

      final badgeFinder = find.descendant(
        of: find.byType(PositionedDirectional),
        matching: find.byType(Container),
      );
      expect(badgeFinder, findsOneWidget);
      final badge = tester.widget<Container>(badgeFinder);
      final dec = badge.decoration as BoxDecoration;
      expect(dec.shape, BoxShape.circle);
      expect(dec.color, AppColors.surface);
      expect(dec.border, Border.all(color: AppColors.borderStrong, width: 2));

      final material = _cardMaterial(tester);
      expect(material.color, AppColors.surface);
      final shape = material.shape! as RoundedRectangleBorder;
      expect(shape.side.color, AppColors.border);

      expect(_cardSemantics(tester).properties.selected, isFalse);
    },
  );

  testWidgets(
    'selecting=true, selected=true shows checked badge, green border/tint, and semantics selected=true',
    (tester) async {
      await _pumpSelectionCard(tester, selecting: true, selected: true);

      final checkFinder = find.byIcon(Icons.check_rounded);
      expect(checkFinder, findsOneWidget);
      final check = tester.widget<Icon>(checkFinder);
      expect(check.size, 18);
      expect(check.color, AppColors.onGreen);

      final badgeFinder = find.descendant(
        of: find.byType(PositionedDirectional),
        matching: find.byType(Container),
      );
      expect(badgeFinder, findsOneWidget);
      final badge = tester.widget<Container>(badgeFinder);
      final dec = badge.decoration as BoxDecoration;
      expect(dec.shape, BoxShape.circle);
      expect(dec.color, AppColors.green);

      final material = _cardMaterial(tester);
      expect(material.color, AppColors.greenTint);
      final shape = material.shape! as RoundedRectangleBorder;
      expect(shape.side.color, AppColors.green);
      expect(shape.side.width, 2);

      expect(_cardSemantics(tester).properties.selected, isTrue);
    },
  );
}
