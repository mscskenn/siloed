import 'dart:ui';

import 'package:dockeeper/l10n/locale_resolution.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('unsupported device language falls back to English', () {
    expect(resolveLocale(const Locale('fr'), null), const Locale('en'));
  });
  test('Tagalog device language is used', () {
    expect(resolveLocale(const Locale('tl'), null), const Locale('tl'));
  });
  test('English device language is used', () {
    expect(resolveLocale(const Locale('en'), null), const Locale('en'));
  });
  test('country code is ignored, language only', () {
    expect(resolveLocale(const Locale('tl', 'PH'), null), const Locale('tl'));
  });
  test('no device locale and no saved setting gives English', () {
    expect(resolveLocale(null, null), const Locale('en'));
  });
  test('saved tl wins over a French device', () {
    expect(resolveLocale(const Locale('fr'), 'tl'), const Locale('tl'));
  });
  test('saved en wins over a Tagalog device', () {
    expect(resolveLocale(const Locale('tl'), 'en'), const Locale('en'));
  });
  test('saved value other than en or tl is ignored', () {
    expect(resolveLocale(const Locale('tl'), 'fr'), const Locale('tl'));
    expect(resolveLocale(const Locale('fr'), 'xx'), const Locale('en'));
  });
}
