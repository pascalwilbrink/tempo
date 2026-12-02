import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/holidays/domain/dutch_holiday_calendar.dart';

void main() {
  test('computes Easter Sunday', () {
    expect(DutchHolidayCalendar.easterSunday(2024), DateTime(2024, 3, 31));
    expect(DutchHolidayCalendar.easterSunday(2025), DateTime(2025, 4, 20));
    expect(DutchHolidayCalendar.easterSunday(2026), DateTime(2026, 4, 5));
    expect(DutchHolidayCalendar.easterSunday(2027), DateTime(2027, 3, 28));
    expect(DutchHolidayCalendar.easterSunday(2038), DateTime(2038, 4, 25));
  });

  test('lists the 2026 Dutch holidays', () {
    final suggestions = const DutchHolidayCalendar().holidaysFor(2026);
    final byName = {
      for (final s in suggestions) s.holiday.name: s.holiday.date,
    };

    expect(byName, {
      "New Year's Day": DateTime(2026, 1, 1),
      'Good Friday': DateTime(2026, 4, 3),
      'Easter Monday': DateTime(2026, 4, 6),
      "King's Day": DateTime(2026, 4, 27),
      'Liberation Day': DateTime(2026, 5, 5),
      'Ascension Day': DateTime(2026, 5, 14),
      'Whit Monday': DateTime(2026, 5, 25),
      'Christmas Day': DateTime(2026, 12, 25),
      'Second Christmas Day': DateTime(2026, 12, 26),
    });
  });

  test(
    'selects Good Friday never and Liberation Day only in lustrum years',
    () {
      bool selected(int year, String name) => const DutchHolidayCalendar()
          .holidaysFor(year)
          .firstWhere((s) => s.holiday.name == name)
          .selectedByDefault;

      expect(selected(2026, 'Good Friday'), isFalse);
      expect(selected(2026, 'Liberation Day'), isFalse);
      expect(selected(2030, 'Liberation Day'), isTrue);
      expect(selected(2026, 'Easter Monday'), isTrue);
    },
  );

  test("moves King's Day to Saturday when the 27th is a Sunday", () {
    final kingsDay = const DutchHolidayCalendar()
        .holidaysFor(2025)
        .firstWhere((s) => s.holiday.name == "King's Day");

    expect(kingsDay.holiday.date, DateTime(2025, 4, 26));
  });
}
