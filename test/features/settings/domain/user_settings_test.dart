import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/settings/domain/user_settings.dart';

void main() {
  group('UserSettings', () {
    test('defaults to a Monday–Friday, 8-hour, 40-hour week', () {
      const settings = UserSettings();

      expect(settings.workingDays, {1, 2, 3, 4, 5});
      expect(settings.hoursPerDay, 8);
      expect(settings.weeklyHours, 40);
      expect(settings.reminderEnabled, isFalse);
      expect(UserSettings.fromMap(null), settings);
    });

    test('round-trips through a map', () {
      const settings = UserSettings(
        workingDays: {1, 2, 4},
        hoursPerDay: 7.5,
        weeklyHours: 22.5,
        reminderEnabled: true,
        reminderMinute: 16 * 60 + 45,
        reminderWorkingDaysOnly: false,
        dateFormat: DateDisplayFormat.iso,
        use24HourClock: false,
      );

      expect(UserSettings.fromMap(settings.toMap()), settings);
      expect(settings.toMap()['workingDays'], [1, 2, 4]);
    });

    test('ignores invalid stored values', () {
      final settings = UserSettings.fromMap({
        'workingDays': [0, 3, 8, 'x'],
        'dateFormat': 'unknown',
      });

      expect(settings.workingDays, {3});
      expect(settings.dateFormat, DateDisplayFormat.medium);
    });

    test('counts working days and expected hours in a month', () {
      const settings = UserSettings(workingDays: {1, 2, 3, 4}, hoursPerDay: 9);
      // August 2026 starts on a Saturday; Mon–Thu occur 5+4+4+4 = 17 times
      // (Mondays: 3, 10, 17, 24, 31).
      final days = settings.workingDaysInMonth(DateTime(2026, 8, 15));

      expect(days, hasLength(17));
      expect(days.first, DateTime(2026, 8, 3));
      expect(settings.expectedHoursInMonth(DateTime(2026, 8)), 17 * 9);
    });

    test('leaves holidays out of working days and expected hours', () {
      const settings = UserSettings();
      final holidays = {DateTime(2026, 12, 25), DateTime(2026, 12, 26)};
      // December 2026 has 23 weekdays; the 26th is a Saturday.
      final days = settings.workingDaysInMonth(
        DateTime(2026, 12),
        holidays: holidays,
      );

      expect(days, hasLength(22));
      expect(days, isNot(contains(DateTime(2026, 12, 25))));
      expect(
        settings.expectedHoursInMonth(DateTime(2026, 12), holidays: holidays),
        22 * 8,
      );
    });

    test('formats dates in each display format', () {
      final date = DateTime(2026, 12, 2);

      expect(DateDisplayFormat.medium.format(date), 'Dec 2, 2026');
      expect(DateDisplayFormat.dayMonthYear.format(date), '02/12/2026');
      expect(DateDisplayFormat.iso.format(date), '2026-12-02');
    });
  });

  group('UserSettings.shouldRemind', () {
    const settings = UserSettings(
      reminderEnabled: true,
      reminderMinute: 17 * 60,
    );
    // Wednesday.
    final afterTime = DateTime(2026, 12, 2, 17, 5);

    test('reminds after the reminder time when nothing is logged', () {
      expect(settings.shouldRemind(now: afterTime, loggedToday: false), isTrue);
    });

    test('stays quiet before the time, or once something is logged', () {
      expect(
        settings.shouldRemind(
          now: DateTime(2026, 12, 2, 16, 59),
          loggedToday: false,
        ),
        isFalse,
      );
      expect(settings.shouldRemind(now: afterTime, loggedToday: true), isFalse);
    });

    test('skips holidays when limited to working days', () {
      expect(
        settings.shouldRemind(
          now: afterTime,
          loggedToday: false,
          isHoliday: true,
        ),
        isFalse,
      );
      expect(
        settings
            .copyWith(reminderWorkingDaysOnly: false)
            .shouldRemind(now: afterTime, loggedToday: false, isHoliday: true),
        isTrue,
      );
    });

    test('respects working days only and the on/off switch', () {
      final saturday = DateTime(2026, 12, 5, 18);

      expect(settings.shouldRemind(now: saturday, loggedToday: false), isFalse);
      expect(
        settings
            .copyWith(reminderWorkingDaysOnly: false)
            .shouldRemind(now: saturday, loggedToday: false),
        isTrue,
      );
      expect(
        settings
            .copyWith(reminderEnabled: false)
            .shouldRemind(now: afterTime, loggedToday: false),
        isFalse,
      );
    });
  });
}
