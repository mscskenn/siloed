import 'dart:convert';
import 'dart:io';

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
}
