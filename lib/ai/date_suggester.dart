// Task 13: a date suggestion from OCR text. Pure Dart.
//
// The result is only ever a suggestion: the person confirms or edits it, it is
// never saved on its own. Rules: Task 13 brief plus controller rulings 7a-7i
// (.superpowers/sdd/.../task-13-decisions.md).

/// A suggested document date. [ambiguous] is true when day and month could be
/// swapped (both are 12 or less and different); the month-day-year reading is
/// the default then.
class DateSuggestion {
  const DateSuggestion(this.date, this.ambiguous, this.text);

  /// Local midnight.
  final DateTime date;
  final bool ambiguous;

  /// The words as read on the paper, whitespace runs collapsed to one space.
  final String text;
}

const _monthNames = {
  'january': 1, 'jan': 1,
  'february': 2, 'feb': 2,
  'march': 3, 'mar': 3,
  'april': 4, 'apr': 4,
  'may': 5,
  'june': 6, 'jun': 6,
  'july': 7, 'jul': 7,
  'august': 8, 'aug': 8,
  'september': 9, 'sept': 9, 'sep': 9,
  'october': 10, 'oct': 10,
  'november': 11, 'nov': 11,
  'december': 12, 'dec': 12,
  // Tagalog (John, 2026-11-23): full names, then the short forms 'fil' prints.
  'enero': 1, 'ene': 1,
  'pebrero': 2, 'peb': 2,
  'marso': 3,
  'abril': 4, 'abr': 4,
  'mayo': 5,
  'hunyo': 6, 'hun': 6,
  'hulyo': 7, 'hul': 7,
  'agosto': 8, 'ago': 8,
  'setyembre': 9, 'set': 9,
  'oktubre': 10, 'okt': 10,
  'nobyembre': 11, 'nob': 11,
  'disyembre': 12, 'dis': 12,
};

// Longest names first so "September" is not read as "Sep" + "tember".
final _monthPattern = (_monthNames.keys.toList()..sort((a, b) => b.length.compareTo(a.length))).join('|');

// Year slot: 4 digits not followed by a digit, or 2 digits not followed by a digit
// or colon (so the "12" of "Aug 15 12:30" is a time, not a year).
const _year = r'(\d{4}(?!\d)|\d{2}(?![\d:]))';

// 8-15-24, 8/15/2024: no digit directly before or after, the same separator twice.
final _numeric = RegExp(r'(?<!\d)(\d{1,2})([-/])(\d{1,2})\2' + _year);

// Aug 15, 2024 / Aug. 15 2024 / August 15, 2024
final _monthFirst = RegExp(
    '(?<![A-Za-z])($_monthPattern)(?![A-Za-z])\\.?\\s+(\\d{1,2}),?\\s+$_year',
    caseSensitive: false);

// 15 Aug 2024 / 15 August 2024
final _dayFirst = RegExp(
    '(?<!\\d)(\\d{1,2})\\s+($_monthPattern)(?![A-Za-z])\\.?,?\\s+$_year',
    caseSensitive: false);

class _Candidate {
  _Candidate(this.start, this.date, this.ambiguous, this.text);
  final int start;
  final DateTime date;
  final bool ambiguous;
  final String text;
}

/// Returns the first valid date in [ocrText] that is not after [today]
/// (reading order, top first), or null.
DateSuggestion? suggestDate(String ocrText, {required DateTime today}) {
  final limit = DateTime(today.year, today.month, today.day);
  final found = <_Candidate>[];

  for (final m in _numeric.allMatches(ocrText)) {
    final a = int.parse(m.group(1)!), b = int.parse(m.group(3)!);
    final int month, day;
    var ambiguous = false;
    if (a > 12) {
      day = a;
      month = b;
    } else {
      month = a;
      day = b;
      ambiguous = b <= 12 && a != b;
    }
    final d = _build(m.group(4)!, month, day);
    if (d != null) found.add(_Candidate(m.start, d, ambiguous, _words(m)));
  }
  for (final m in _monthFirst.allMatches(ocrText)) {
    if (!_yearFitsName(m.group(1)!, m.group(3)!)) continue;
    final d = _build(m.group(3)!, _monthNames[m.group(1)!.toLowerCase()]!, int.parse(m.group(2)!));
    if (d != null) found.add(_Candidate(m.start, d, false, _words(m)));
  }
  for (final m in _dayFirst.allMatches(ocrText)) {
    if (!_yearFitsName(m.group(2)!, m.group(3)!)) continue;
    final d = _build(m.group(3)!, _monthNames[m.group(2)!.toLowerCase()]!, int.parse(m.group(1)!));
    if (d != null) found.add(_Candidate(m.start, d, false, _words(m)));
  }

  found.sort((x, y) => x.start.compareTo(y.start));
  for (final c in found) {
    if (!c.date.isAfter(limit)) return DateSuggestion(c.date, c.ambiguous, c.text);
  }
  return null;
}

/// The Tagalog short names "set" and "dis" are also common words and prices
/// ("1 SET 20.00"): they count as months only before a 4-digit year (John,
/// 2026-11-24). Every other name takes a 2- or 4-digit year.
bool _yearFitsName(String name, String yearText) {
  final n = name.toLowerCase();
  return (n != 'set' && n != 'dis') || yearText.length == 4;
}

/// A real calendar date, or null. Two-digit years are 20xx; four-digit years
/// are accepted from 1900 to 2099.
DateTime? _build(String yearText, int month, int day) {
  final y = int.parse(yearText);
  final year = yearText.length == 2 ? 2000 + y : y;
  if (year < 1900 || year > 2099) return null;
  if (month < 1 || month > 12 || day < 1) return null;
  final d = DateTime(year, month, day);
  // DateTime rolls 30 Feb over into March: reject anything that moved.
  if (d.year != year || d.month != month || d.day != day) return null;
  return d;
}


/// The matched words with every whitespace run collapsed to one space.
String _words(Match m) => m.group(0)!.replaceAll(RegExp(r'\s+'), ' ').trim();

/// The reading of an ambiguous [date] with day and month swapped, or null when
/// day and month are equal, the swap is not a real date, or it is after
/// [today] (a reading in the future is never offered).
DateTime? otherReading(DateTime date, {required DateTime today}) {
  if (date.day == date.month || date.day > 12) return null;
  final swapped = DateTime(date.year, date.day, date.month);
  final limit = DateTime(today.year, today.month, today.day);
  if (swapped.isAfter(limit)) return null;
  return swapped;
}
