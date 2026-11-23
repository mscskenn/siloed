import 'dart:ui' show Locale;

import 'package:intl/intl.dart';

import '../../domain/models.dart';

/// The locale name `intl` knows for dates: Tagalog uses 'fil' (handoff 7).
String dateLocaleName(Locale l) =>
    l.languageCode == 'tl' ? 'fil' : l.languageCode;

/// "Aug 1, 2025", "Ago 1, 2025" in Tagalog.
String formatDocDate(Locale l, int ms) =>
    DateFormat.yMMMd(dateLocaleName(l))
        .format(DateTime.fromMillisecondsSinceEpoch(ms));

/// "Aug 2025".
String formatMonthYear(Locale l, int year, int month) =>
    DateFormat.yMMM(dateLocaleName(l)).format(DateTime(year, month));

/// "Aug".
String formatMonthShort(Locale l, int month) =>
    DateFormat.MMM(dateLocaleName(l)).format(DateTime(2000, month));

/// The date a card shows: the date on the document, or the day it was added
/// (also when the document has no date), as the setting says.
String cardDate(Locale l, KeeperDocument d, DateBasis basis) =>
    formatDocDate(l, effectiveDateMs(d, basis));

final NumberFormat _peso = NumberFormat.currency(locale: 'en_PH', symbol: '₱');

/// "₱1,450.00" for a total that is a number; the text as it is when it is
/// not one; null when there is no total.
String? formatTotal(String total) {
  final t = total.trim();
  if (t.isEmpty) return null;
  final n = double.tryParse(t.replaceAll(RegExp(r'[₱,\s]'), ''));
  return n == null ? t : _peso.format(n);
}
