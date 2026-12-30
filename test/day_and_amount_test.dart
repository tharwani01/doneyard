import 'package:doneyard/domain/amount.dart';
import 'package:doneyard/domain/day.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Day', () {
    const threeAm = 180;

    test('6.1 1 AM on Tuesday counts for Monday with a 3 AM day end', () {
      final tuesday = Day.of(2026, 12, 29);
      expect(
        Day.at(DateTime(2026, 12, 29, 1), dayEndMinutes: threeAm),
        tuesday - 1,
      );
    });

    test('6.2 2:59 AM is Monday and 3:00 AM is Tuesday', () {
      final tuesday = Day.of(2026, 12, 29);
      expect(
        Day.at(DateTime(2026, 12, 29, 2, 59), dayEndMinutes: threeAm),
        tuesday - 1,
      );
      expect(
        Day.at(DateTime(2026, 12, 29, 3), dayEndMinutes: threeAm),
        tuesday,
      );
    });

    test('the next day starts at the day end', () {
      expect(
        nextDayStart(DateTime(2026, 12, 31, 23), dayEndMinutes: threeAm),
        DateTime(2027, 1, 1, 3),
      );
      expect(
        nextDayStart(DateTime(2027, 1, 1, 1), dayEndMinutes: threeAm),
        DateTime(2027, 1, 1, 3),
      );
      expect(nextDayStart(DateTime(2026, 12, 31, 23)), DateTime(2027));
    });

    test('days are whole across leap years and before 1970', () {
      expect(Day.of(2028, 3, 1) - 1, Day.of(2028, 2, 29));
      expect(Day.of(1969, 12, 31), const Day(-1));
      expect(const Day(-1).date, DateTime.utc(1969, 12, 31));
    });
  });

  group('Amount', () {
    Amount? read(String text, [String locale = 'en_AU']) =>
        AmountFormat(locale).parse(text).amount;
    AmountError? errorOf(String text, [String locale = 'en_AU']) =>
        AmountFormat(locale).parse(text).error;

    test('E13 reads 1,5 in German and ١٫٥ in Arabic as one and a half', () {
      expect(read('1,5', 'de_DE'), const Amount(1500));
      expect(read('١٫٥', 'ar_EG'), const Amount(1500));
      expect(read('१.५', 'hi_IN'), const Amount(1500));
      expect(read('1.5', 'de_DE'), const Amount(1500));
      expect(read('1,5'), const Amount(1500));
    });

    test('understands thousands separators', () {
      expect(read('10,000'), const Amount.whole(10000));
      expect(read('10.000', 'de_DE'), const Amount.whole(10000));
      expect(read('1.234,5', 'de_DE'), const Amount(1234500));
      expect(read('1,00,000', 'en_IN'), const Amount.whole(100000));
      expect(read('10\u202F000', 'fr_FR'), const Amount.whole(10000));
    });

    test('4.4 refuses negatives, letters and very long numbers', () {
      expect(errorOf('-5'), AmountError.notPositive);
      expect(errorOf('0'), AmountError.notPositive);
      expect(errorOf('five'), AmountError.notANumber);
      expect(errorOf('1.2.3'), AmountError.notANumber);
      expect(errorOf('.'), AmountError.notANumber);
      expect(errorOf('12345678901234567890'), AmountError.tooLarge);
      expect(errorOf('1.2345'), AmountError.tooPrecise);
      expect(errorOf('  '), AmountError.empty);
    });

    test('text for editing reads back as the same amount', () {
      for (final locale in ['en_AU', 'de_DE', 'fr_FR', 'ar_EG', 'hi_IN']) {
        final format = AmountFormat(locale);
        for (final amount in const [Amount(1500), Amount.whole(1234567)]) {
          expect(
            format.parse(format.formatForEditing(amount)).amount,
            amount,
            reason: locale,
          );
          expect(
            format.parse(format.format(amount)).amount,
            amount,
            reason: locale,
          );
        }
      }
    });
  });
}
