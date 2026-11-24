// Task 13: date suggestions from OCR text. Pure Dart, synthetic text only.
import 'package:dockeeper/ai/date_suggester.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 11, 23);

  DateSuggestion? s(String text, {DateTime? now}) => suggestDate(text, today: now ?? today);

  void expectDate(DateSuggestion? r, int y, int m, int d, {required bool ambiguous}) {
    expect(r, isNotNull);
    expect(r!.date, DateTime(y, m, d));
    expect(r.ambiguous, ambiguous);
  }

  group('brief cases', () {
    test('Date: 8-15-24 is 15 Aug 2024, not ambiguous', () {
      expectDate(s('Date: 8-15-24'), 2024, 8, 15, ambiguous: false);
    });

    test('8-1-25 is 1 Aug 2025 and ambiguous (Review Focus 3)', () {
      expectDate(s('8-1-25'), 2025, 8, 1, ambiguous: true);
    });

    test('Aug 15, 2024 and 15 Aug 2024 agree', () {
      final a = s('Aug 15, 2024'), b = s('15 Aug 2024');
      expectDate(a, 2024, 8, 15, ambiguous: false);
      expectDate(b, 2024, 8, 15, ambiguous: false);
      expect(a!.date, b!.date);
    });

    test('31/12/2024 is 31 Dec 2024', () {
      expectDate(s('31/12/2024'), 2024, 12, 31, ambiguous: false);
    });

    test('M/D/YYYY', () {
      expectDate(s('3/14/2023'), 2023, 3, 14, ambiguous: false);
    });

    test('a future date is rejected', () {
      expect(s('Date: 1/5/2027'), isNull);
      expect(s('12-31-26'), isNull);
    });

    test('no date here is null', () {
      expect(s('no date here'), isNull);
      expect(s(''), isNull);
    });
  });

  group('rulings 7a-7i', () {
    test('a: mixed separators do not match', () {
      expect(s('8-15/24'), isNull);
      expect(s('8/15-2024'), isNull);
    });

    test('a: digits glued to a longer number give no date', () {
      expect(s('Tel 0917-12-2024'), isNull); // digit directly before
      expect(s('8-15-20245'), isNull); // digit directly after
      expect(s('555-123-4567'), isNull);
      expect(s('No. 20409123-45'), isNull);
      expect(s('Ref 20409-15-24'), isNull); // glued to the 5-digit run before the dash
    });

    test('a: a valid date next to non-digits still matches', () {
      expectDate(s('(8-15-24)'), 2024, 8, 15, ambiguous: false);
      expectDate(s('RCPT#20409 on 8/15/2024.'), 2024, 8, 15, ambiguous: false);
    });

    test('b: month-name forms', () {
      for (final t in [
        'Aug 15, 2024',
        'Aug 15 2024',
        'Aug. 15, 2024',
        'August 15, 2024',
        '15 Aug 2024',
        '15 August 2024',
        '15 AUG 2024',
        'aug 15, 2024',
      ]) {
        expectDate(s(t), 2024, 8, 15, ambiguous: false);
      }
    });

    test('b: Sept and every month', () {
      expectDate(s('Sept 3, 2024'), 2024, 9, 3, ambiguous: false);
      expectDate(s('September 3, 2024'), 2024, 9, 3, ambiguous: false);
      final names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      for (var i = 0; i < 12; i++) {
        expectDate(s('${names[i]} 2, 2023'), 2023, i + 1, 2, ambiguous: false);
      }
    });

    test('b: month-name dates are never ambiguous, 2-digit year means 20xx', () {
      expectDate(s('Mar 4, 05'), 2005, 3, 4, ambiguous: false);
      expectDate(s('4 Mar 05'), 2005, 3, 4, ambiguous: false);
    });

    test('b: a month name inside another word is not a month', () {
      expect(s('Marching 4, 2024'), isNull);
      expect(s('Decade 4, 2024'), isNull);
    });

    test('b: a time after the year slot is not a year', () {
      expect(s('Aug 15 12:30'), isNull);
    });

    test('c: 2-digit year is 20xx, 4-digit 1900..2099 accepted, others not', () {
      expectDate(s('6/30/05'), 2005, 6, 30, ambiguous: false);
      expectDate(s('6/30/1999'), 1999, 6, 30, ambiguous: false);
      expectDate(s('6/30/1900'), 1900, 6, 30, ambiguous: false);
      expect(s('6/30/1899'), isNull);
      expect(s('6/30/2100'), isNull);
    });

    test('d: invalid calendar dates are not candidates', () {
      expect(s('2-30-24'), isNull);
      expect(s('13-13-24'), isNull);
      expect(s('0-5-24'), isNull);
      expect(s('5-0-24'), isNull);
      expect(s('Feb 30, 2024'), isNull);
      expect(s('2-29-23'), isNull); // 2023 is not a leap year
      expectDate(s('2-29-24'), 2024, 2, 29, ambiguous: false);
    });

    test('e: today is accepted, tomorrow is not, time of day is ignored', () {
      expectDate(s('11/23/2026'), 2026, 11, 23, ambiguous: false);
      expect(s('11/24/2026'), isNull);
      expectDate(s('Nov 23, 2026', now: DateTime(2026, 11, 23, 0, 0, 1)), 2026, 11, 23, ambiguous: false);
      expectDate(s('Nov 23, 2026', now: DateTime(2026, 11, 23, 23, 59)), 2026, 11, 23, ambiguous: false);
    });

    test('e: an ambiguous date whose month-day reading is future is rejected, not flipped', () {
      // today is 23 Nov 2026. 12-5-26 read as month-day is 5 Dec 2026 (future).
      // Day-month would be 12 May 2026 (past), but the default is month-day-year.
      expect(s('12-5-26'), isNull);
    });

    test('f: both numbers <= 12 and different is ambiguous, month-day-year', () {
      expectDate(s('3-4-24'), 2024, 3, 4, ambiguous: true);
      expectDate(s('4/3/2024'), 2024, 4, 3, ambiguous: true);
    });

    test('f: equal day and month is not ambiguous', () {
      expectDate(s('5-5-24'), 2024, 5, 5, ambiguous: false);
    });

    test('f: one number above 12 is the day, not ambiguous', () {
      expectDate(s('8-15-24'), 2024, 8, 15, ambiguous: false);
      expectDate(s('15-8-24'), 2024, 8, 15, ambiguous: false);
      expectDate(s('13/1/2024'), 2024, 1, 13, ambiguous: false);
    });

    test('g: the first valid non-future candidate in reading order wins', () {
      expectDate(s('Issued 8-15-24, due 9-1-24'), 2024, 8, 15, ambiguous: false);
      expectDate(s('Due 15 Aug 2024 ... printed 9-1-24'), 2024, 8, 15, ambiguous: false);
      expectDate(s('Printed 9-1-24 ... Due 15 Aug 2024'), 2024, 9, 1, ambiguous: true);
    });

    test('g: invalid and future candidates are skipped', () {
      expectDate(s('2-30-24 then 1/1/2030 then Mar 4, 2020'), 2020, 3, 4, ambiguous: false);
    });

    test('h: result is local midnight', () {
      final r = s('Aug 15, 2024')!;
      expect(r.date.isUtc, isFalse);
      expect(r.date.hour, 0);
      expect(r.date.minute, 0);
    });

    test('i: Tagalog month names, full and short, both orders (John 2026-11-23)', () {
      const full = ['Enero', 'Pebrero', 'Marso', 'Abril', 'Mayo', 'Hunyo', 'Hulyo', 'Agosto', 'Setyembre', 'Oktubre', 'Nobyembre', 'Disyembre'];
      for (var i = 0; i < 12; i++) {
        expectDate(s('${full[i]} 15, 2023'), 2023, i + 1, 15, ambiguous: false);
        expectDate(s('15 ${full[i]} 2023'), 2023, i + 1, 15, ambiguous: false);
        expectDate(s('15 ${full[i].toUpperCase()} 2023'), 2023, i + 1, 15, ambiguous: false);
        expectDate(s('${full[i].toLowerCase()} 15 2023'), 2023, i + 1, 15, ambiguous: false);
      }
      const short = {'ene': 1, 'peb': 2, 'mar': 3, 'abr': 4, 'may': 5, 'hun': 6, 'hul': 7, 'ago': 8, 'set': 9, 'okt': 10, 'nob': 11, 'dis': 12};
      short.forEach((k, m) {
        expectDate(s('$k 15, 2023'), 2023, m, 15, ambiguous: false);
        expectDate(s('15 $k. 2023'), 2023, m, 15, ambiguous: false);
      });
      expectDate(s('Agosto 15, 2024'), 2024, 8, 15, ambiguous: false);
      expectDate(s('15 Enero 2024'), 2024, 1, 15, ambiguous: false);
    });

    test('set and dis need a 4-digit year (John 2026-11-24)', () {
      expectDate(s('1 SET 20.00\nDate 8/15/2024'), 2024, 8, 15, ambiguous: false);
      expect(s('1 SET 20.00'), isNull);
      expect(s('Dis 1 25'), isNull);
      expect(s('Set 4 24'), isNull);
      expectDate(s('Set 4, 2024'), 2024, 9, 4, ambiguous: false);
      expectDate(s('Dis 1 2025'), 2025, 12, 1, ambiguous: false);
      expectDate(s('1 set 2024'), 2024, 9, 1, ambiguous: false);
      // other short names still take a 2-digit year
      expectDate(s('15 Ago 24'), 2024, 8, 15, ambiguous: false);
    });

    test('i: Tagalog names need word boundaries', () {
      expect(s('Settle 4, 2024'), isNull);
      expect(s('Disco 4, 2024'), isNull);
      expect(s('Agosto2024'), isNull);
      expect(s('Agostos 15, 2024'), isNull);
    });
  });

  group('year slot (C8)', () {
    test('a colon after a 4-digit year does not stop the date', () {
      expectDate(s('8/15/2024:'), 2024, 8, 15, ambiguous: false);
      expectDate(s('Date 8/15/2024: total'), 2024, 8, 15, ambiguous: false);
    });

    test('a colon after a 2-digit year still means a time', () {
      expect(s('Aug 15 12:30'), isNull);
      expect(s('8-15-24:'), isNull);
    });

    test('5 digits stay rejected', () {
      expect(s('8-15-20245'), isNull);
    });
  });

  group('text as read (ruling 1)', () {
    test('the matched words, whitespace collapsed', () {
      expect(s('8-1-25')!.text, '8-1-25');
      expect(s('Date: 8/15/2024')!.text, '8/15/2024');
      expect(s('Aug.  15,\n2024')!.text, 'Aug. 15, 2024');
      expect(s('15\tAugust   2024')!.text, '15 August 2024');
      expect(s('15 Agosto 2024')!.text, '15 Agosto 2024');
      expect(s('Agosto 15, 2024')!.text, 'Agosto 15, 2024');
    });
  });

  group('otherReading (ruling 5)', () {
    final t = DateTime(2026, 11, 23);
    test('swaps day and month', () {
      expect(otherReading(DateTime(2025, 8, 1), today: t), DateTime(2025, 1, 8));
    });
    test('null when day == month', () {
      expect(otherReading(DateTime(2025, 5, 5), today: t), isNull);
    });
    test('null when the swap is not a real date (day above 12)', () {
      expect(otherReading(DateTime(2025, 8, 15), today: t), isNull);
    });
    test('null when after today, offered when on or before today', () {
      expect(otherReading(DateTime(2026, 5, 12), today: t), isNull); // 2026-12-05 is future
      expect(otherReading(DateTime(2026, 3, 4), today: t), DateTime(2026, 4, 3));
      expect(otherReading(DateTime(2026, 11, 12), today: DateTime(2026, 12, 11)), DateTime(2026, 12, 11));
      expect(otherReading(DateTime(2026, 11, 12), today: DateTime(2026, 12, 10, 18)), isNull);
    });
  });
}
