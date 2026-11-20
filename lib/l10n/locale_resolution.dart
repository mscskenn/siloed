import 'dart:ui';

const _supportedLanguages = {'en', 'tl'};

/// Picks the app language.
///
/// A saved choice (`'en'` or `'tl'`) wins. Otherwise the phone language is
/// used if it is Tagalog or English; any other language gives English.
/// Only language codes are compared (country is ignored).
Locale resolveLocale(Locale? device, String? saved) {
  if (saved != null && _supportedLanguages.contains(saved)) {
    return Locale(saved);
  }
  final deviceLanguage = device?.languageCode;
  if (deviceLanguage != null && _supportedLanguages.contains(deviceLanguage)) {
    return Locale(deviceLanguage);
  }
  return const Locale('en');
}
