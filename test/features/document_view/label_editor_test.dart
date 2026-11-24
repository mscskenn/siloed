// Task 18b: the pure parts of the label editors.
import 'package:dockeeper/features/document_view/label_editor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sourceSuggestions', () {
    const counts = {
      'Mercury Drug': 3,
      'Meralco': 1,
      'Puregold': 5,
      'Mercado Store': 1,
      'mercy hospital': 1,
      'Zeta': 2,
      'Alpha': 2,
    };

    test('no text: the most used first, ties alphabetical, at most 5', () {
      expect(sourceSuggestions('', counts), [
        'Puregold',
        'Mercury Drug',
        'Alpha',
        'Zeta',
        'Meralco',
      ]);
      expect(sourceSuggestions('  ', counts), sourceSuggestions('', counts));
      expect(sourceSuggestions('', counts, max: 2), [
        'Puregold',
        'Mercury Drug',
      ]);
    });

    test('text: sources that contain it, ignoring case', () {
      expect(sourceSuggestions('GOLD', counts), ['Puregold']);
      expect(sourceSuggestions('zzz', counts), isEmpty);
    });

    test('prefix matches first, then by count, then alphabetical', () {
      expect(
        sourceSuggestions('mer', counts),
        ['Mercury Drug', 'Meralco', 'Mercado Store', 'mercy hospital'],
        reason: 'all four start with "mer": by count, then alphabetical (ignoring case)',
      );
      // "Puregold" has more documents, but "Gold Mart" starts with the text.
      expect(sourceSuggestions('gold', {'Puregold': 9, 'Gold Mart': 1}), [
        'Gold Mart',
        'Puregold',
      ]);
    });

    test('a source equal to the typed text (ignoring case and spaces at the ends) is left out', () {
      expect(sourceSuggestions('meralco', counts), isEmpty);
      expect(sourceSuggestions('  MERALCO ', counts), isEmpty);
      expect(sourceSuggestions('merc', counts), isNot(contains('Meralco')));
    });

    test('blank sources are never suggested', () {
      expect(sourceSuggestions('', {'': 4, '  ': 2, 'A': 1}), ['A']);
    });

    test('an empty map gives nothing', () {
      expect(sourceSuggestions('x', const {}), isEmpty);
    });
  });

  group('normalizeTotal', () {
    test('numbers are kept without a peso sign, commas or spaces', () {
      expect(normalizeTotal('1450.00'), '1450.00');
      expect(normalizeTotal('1,450.00'), '1450.00');
      expect(normalizeTotal('₱ 1,450'), '1450');
      expect(normalizeTotal(' 12 345.5 '), '12345.5');
      expect(normalizeTotal('.5'), '.5');
      expect(normalizeTotal('7.'), '7.');
      expect(normalizeTotal('0'), '0');
    });

    test('empty stays empty', () {
      expect(normalizeTotal(''), '');
      expect(normalizeTotal('  '), '');
      expect(normalizeTotal('₱'), '');
    });

    test('anything that is not a plain number of 0 or more is refused', () {
      for (final bad in [
        'abc',
        '-5',
        '12.3.4',
        '1e5',
        'NaN',
        'Infinity',
        '12a',
        '0x10',
        '1,2,x',
      ]) {
        expect(normalizeTotal(bad), isNull, reason: bad);
      }
    });
  });
}
