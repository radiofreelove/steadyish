import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

void main() {
  group('formatUtcLongDate', () {
    test('formats every English month as Month D, YYYY', () {
      const expected = [
        'January 1, 2027',
        'February 2, 2027',
        'March 3, 2027',
        'April 4, 2027',
        'May 5, 2027',
        'June 6, 2027',
        'July 7, 2027',
        'August 8, 2027',
        'September 9, 2027',
        'October 10, 2027',
        'November 20, 2027',
        'December 31, 2027',
      ];
      const days = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 20, 31];
      for (var i = 0; i < 12; i++) {
        expect(
          formatUtcLongDate(DateTime.utc(2027, i + 1, days[i])),
          expected[i],
        );
      }
    });

    test('normalizes non-UTC DateTime inputs across midnight boundaries', () {
      final afterUtcMidnight = DateTime.utc(2027, 1, 1, 0, 30).toLocal();
      final beforeUtcMidnight = DateTime.utc(2026, 12, 31, 23, 30).toLocal();
      expect(afterUtcMidnight.isUtc, isFalse);
      expect(beforeUtcMidnight.isUtc, isFalse);
      expect(formatUtcLongDate(afterUtcMidnight), 'January 1, 2027');
      expect(formatUtcLongDate(beforeUtcMidnight), 'December 31, 2026');

      final localMidnight = DateTime(2027, 3, 15);
      expect(
        formatUtcLongDate(localMidnight),
        formatUtcLongDate(localMidnight.toUtc()),
      );
    });
  });

  group('formatUtcMonthYear', () {
    test('formats every English month as Month YYYY', () {
      const expected = [
        'January 2027',
        'February 2027',
        'March 2027',
        'April 2027',
        'May 2027',
        'June 2027',
        'July 2027',
        'August 2027',
        'September 2027',
        'October 2027',
        'November 2027',
        'December 2027',
      ];
      for (var i = 0; i < 12; i++) {
        expect(formatUtcMonthYear(DateTime.utc(2027, i + 1, 15)), expected[i]);
      }
    });

    test('normalizes non-UTC DateTime inputs across month and year edges', () {
      final startOfYear = DateTime.utc(2027, 1, 1, 0, 15).toLocal();
      final endOfYear = DateTime.utc(2026, 12, 31, 23, 45).toLocal();
      expect(startOfYear.isUtc, isFalse);
      expect(endOfYear.isUtc, isFalse);
      expect(formatUtcMonthYear(startOfYear), 'January 2027');
      expect(formatUtcMonthYear(endOfYear), 'December 2026');
    });
  });

  group('parseWireDate', () {
    test('parses YYYY-MM-DD as UTC midnight', () {
      final parsed = parseWireDate('2027-01-20');
      expect(parsed.isUtc, isTrue);
      expect(parsed, DateTime.utc(2027, 1, 20));
      expect(formatUtcLongDate(parsed), 'January 20, 2027');
    });

    test('accepts a valid leap day', () {
      expect(parseWireDate('2028-02-29'), DateTime.utc(2028, 2, 29));
    });

    test('rejects invalid formats and non-existent calendar days', () {
      for (final bad in [
        '',
        '2027-1-20',
        '2027-02-29',
        '2027-02-30',
        '2027-13-01',
        '2027-01-20T00:00:00Z',
        'not-a-date',
      ]) {
        expect(
          () => parseWireDate(bad),
          throwsFormatException,
          reason: 'should reject "$bad"',
        );
      }
    });
  });
}
