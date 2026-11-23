// Task 13: a date suggestion from OCR text. Pure Dart.
//
// The result is only ever a suggestion: the person confirms or edits it, it is
// never saved on its own. Rules: Task 13 brief plus controller rulings 7a-7i
// (.superpowers/sdd/.../task-13-decisions.md).

/// A suggested document date. [ambiguous] is true when day and month could be
/// swapped (both are 12 or less and different); the month-day-year reading is
/// the default then.
class DateSuggestion {
  const DateSuggestion(this.date, this.ambiguous);

  /// Local midnight.
  final DateTime date;
  final bool ambiguous;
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
};

// Longest names first so "September" is not read as "Sep" + "tember".
final _monthPattern = (_monthNames.keys.toList()..sort((a, b) => b.length.compareTo(a.length))).join('|');

// Year slot: 4 or 2 digits, not followed by another digit (or a colon, so the
// "12" of "Aug 15 12:30" is a time, not a year).
const _year = r'(\d{4}|\d{2})(?![\d:])';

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
  _Candidate(this.start, this.date, this.ambiguous);
  final int start;
  final DateTime date;
  final bool ambiguous;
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
    if (d != null) found.add(_Candidate(m.start, d, ambiguous));
  }
  for (final m in _monthFirst.allMatches(ocrText)) {
    final d = _build(m.group(3)!, _monthNames[m.group(1)!.toLowerCase()]!, int.parse(m.group(2)!));
    if (d != null) found.add(_Candidate(m.start, d, false));
  }
  for (final m in _dayFirst.allMatches(ocrText)) {
    final d = _build(m.group(3)!, _monthNames[m.group(2)!.toLowerCase()]!, int.parse(m.group(1)!));
    if (d != null) found.add(_Candidate(m.start, d, false));
  }

  found.sort((x, y) => x.start.compareTo(y.start));
  for (final c in found) {
    if (!c.date.isAfter(limit)) return DateSuggestion(c.date, c.ambiguous);
  }
  return null;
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
