import 'public_holiday.dart';

/// Official Dutch public holidays that can fall on a weekday.
///
/// Easter Sunday and Whit Sunday are left out because they are always on a
/// Sunday. Good Friday and Liberation Day (outside lustrum years) are only a
/// day off under some contracts, so they are suggested but not selected.
class DutchHolidayCalendar implements HolidayCalendar {
  const DutchHolidayCalendar();

  @override
  String get name => 'Netherlands';

  @override
  List<SuggestedHoliday> holidaysFor(int year) {
    final easter = easterSunday(year);
    DateTime afterEaster(int days) =>
        DateTime(easter.year, easter.month, easter.day + days);
    final kingsDay = DateTime(year, 4, 27).weekday == DateTime.sunday
        ? DateTime(year, 4, 26)
        : DateTime(year, 4, 27);
    final lustrum = year % 5 == 0;

    SuggestedHoliday day(
      DateTime date,
      String name, {
      bool selected = true,
      String? note,
    }) => SuggestedHoliday(
      PublicHoliday(date: date, name: name),
      selectedByDefault: selected,
      note: note,
    );

    return [
      day(DateTime(year), "New Year's Day"),
      day(
        afterEaster(-2),
        'Good Friday',
        selected: false,
        note: 'Day off under some contracts',
      ),
      day(afterEaster(1), 'Easter Monday'),
      day(kingsDay, "King's Day"),
      day(
        DateTime(year, 5, 5),
        'Liberation Day',
        selected: lustrum,
        note: lustrum ? null : 'Usually a day off only every five years',
      ),
      day(afterEaster(39), 'Ascension Day'),
      day(afterEaster(50), 'Whit Monday'),
      day(DateTime(year, 12, 25), 'Christmas Day'),
      day(DateTime(year, 12, 26), 'Second Christmas Day'),
    ];
  }

  /// Easter Sunday (Gregorian calendar), using the anonymous Gregorian
  /// algorithm.
  static DateTime easterSunday(int year) {
    final a = year % 19;
    final b = year ~/ 100;
    final c = year % 100;
    final d = b ~/ 4;
    final e = b % 4;
    final f = (b + 8) ~/ 25;
    final g = (b - f + 1) ~/ 3;
    final h = (19 * a + b - d - g + 15) % 30;
    final i = c ~/ 4;
    final k = c % 4;
    final l = (32 + 2 * e + 2 * i - h - k) % 7;
    final m = (a + 11 * h + 22 * l) ~/ 451;
    final month = (h + l - 7 * m + 114) ~/ 31;
    final day = (h + l - 7 * m + 114) % 31 + 1;
    return DateTime(year, month, day);
  }
}
