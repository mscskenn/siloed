import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _load(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

Set<String> _messageKeys(Map<String, dynamic> arb) =>
    arb.keys.where((k) => !k.startsWith('@')).toSet();

void main() {
  final en = _load('lib/l10n/app_en.arb');
  final tl = _load('lib/l10n/app_tl.arb');

  test('English and Tagalog ARB files have the same message keys', () {
    expect(_messageKeys(tl), _messageKeys(en));
  });

  test('no Tagalog value is empty', () {
    for (final key in _messageKeys(tl)) {
      final value = tl[key];
      expect(value, isA<String>(), reason: 'tl "$key" is not a string');
      expect((value as String).trim(), isNotEmpty, reason: 'tl "$key" empty');
    }
  });

  test('no Tagalog string uses ICU plural (avoids _ceb_rule bug for 2,3,5...)', () {
    for (final key in _messageKeys(tl)) {
      final value = tl[key] as String;
      expect(
        value,
        isNot(contains(', plural,')),
        reason: 'tl "$key" must not use ICU plural syntax',
      );
    }
  });

  test('Tagalog count strings show the exact count for 1, 2, 3, 4, 5, 10', () {
    final l = lookupAppLocalizations(const Locale('tl'));
    for (final n in [1, 2, 3, 4, 5, 10]) {
      expect(l.importDoneCount(n), 'Na-save ang $n dokumento.');
      expect(
        l.importSkippedTooBig(n),
        'Lampas 100 MB ang $n file kaya nilaktawan.',
      );
      expect(l.discardPhotosTitle(n), 'Itatapon ba ang mga litrato?');
      expect(
        l.tooManyTries(n),
        'Masyadong maraming subok. Maghintay ng $n segundo.',
      );
      expect(l.docCount(n), '$n dokumento');
      expect(l.showNDocs(n), 'Ipakita ang $n dokumento');
      expect(l.pagesAdded(n), 'Naidagdag ang $n pahina.');
      expect(l.daysLeft(n), '$n araw pa');
      expect(l.pageCount(n), '$n pahina');
      expect(l.copySavedCount(n), 'Na-save ang $n file sa telepono mo.');
      expect(
        l.importConfirmMany(n),
        'Sigurado ka bang gusto mong idagdag ang $n dokumentong ito sa Siloed?',
      );
      expect(l.importAddMany(n), 'Idagdag ang $n dokumento');
      expect(l.selectedCount(n), '$n napili');
      expect(l.moveToTrashCount(n), 'Ilipat sa basurahan ($n)');
      expect(
        l.trashManyConfirmTitle(n),
        'Ilipat sa basurahan ang $n dokumento?',
      );
      expect(
        l.movedToTrashCount(n),
        'Inilipat sa basurahan ang $n dokumento.',
      );
    }
  });
}
