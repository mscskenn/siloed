// Task 18a ruling 14: category keys stay English in the vault; the screens
// show the label of the active language.
import 'dart:ui';

import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/common/category_label.dart';
import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final tl = lookupAppLocalizations(const Locale('tl'));

  test('the six default keys have a label in both languages', () {
    expect(AppSettings.defaultCategories, ['receipt', 'bill', 'id', 'warranty', 'school', 'other']);
    expect([for (final k in AppSettings.defaultCategories) categoryLabel(en, k)],
        ['Receipt', 'Bill', 'ID', 'Warranty', 'School', 'Other']);
    expect([for (final k in AppSettings.defaultCategories) categoryLabel(tl, k)],
        ['Resibo', 'Bayarin', 'ID', 'Warranty', 'Paaralan', 'Iba pa']);
  });

  test('any other key is returned as it is', () {
    expect(categoryLabel(tl, 'Pets'), 'Pets');
    expect(categoryLabel(en, 'RECEIPT'), 'RECEIPT', reason: 'keys are exact');
    expect(categoryLabel(en, ''), '');
  });

  test('categoryLabels is the map of the six', () {
    expect(categoryLabels(tl), {
      'receipt': 'Resibo',
      'bill': 'Bayarin',
      'id': 'ID',
      'warranty': 'Warranty',
      'school': 'Paaralan',
      'other': 'Iba pa',
    });
    expect(categoryLabels(en).keys, AppSettings.defaultCategories);
  });
}
