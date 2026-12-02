import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/leave/domain/leave_balance.dart';
import 'package:tempo/features/leave/domain/leave_day.dart';

LeaveDay _day(
  DateTime date, [
  LeaveType type = LeaveType.vacation,
  double hours = 8,
]) => LeaveDay(
  id: leaveDayId(date),
  date: date,
  type: type,
  hours: hours,
  createdAt: date,
  updatedAt: date,
);

void main() {
  // Wednesday.
  final today = DateTime(2026, 12, 2, 15, 30);

  group('LeaveBalance.compute', () {
    test('splits used and planned hours around today', () {
      final balance = LeaveBalance.compute(
        type: LeaveType.vacation,
        allowance: 224,
        today: today,
        days: [
          _day(DateTime(2026, 5, 6)),
          _day(DateTime(2026, 12, 2), LeaveType.vacation, 4), // half day
          _day(DateTime(2026, 12, 21)),
          _day(DateTime(2026, 12, 22)),
          _day(DateTime(2026, 8, 3), LeaveType.rnd),
        ],
      );

      expect(balance.used, 12);
      expect(balance.planned, 16);
      expect(balance.booked, 28);
      expect(balance.remaining, 196);
    });

    test('finds the next planned block, bridging weekends', () {
      final balance = LeaveBalance.compute(
        type: LeaveType.vacation,
        allowance: 224,
        today: today,
        days: [
          // Fri 18 and Mon 21 – Thu 24 form one block; Mon 28 does not.
          _day(DateTime(2026, 12, 18)),
          _day(DateTime(2026, 12, 21)),
          _day(DateTime(2026, 12, 22)),
          _day(DateTime(2026, 12, 23)),
          _day(DateTime(2026, 12, 24)),
          _day(DateTime(2026, 12, 28)),
        ],
      );

      expect(
        balance.nextPlanned,
        DateRange(DateTime(2026, 12, 18), DateTime(2026, 12, 24)),
      );
    });

    test('has no next planned block without future days', () {
      final balance = LeaveBalance.compute(
        type: LeaveType.rnd,
        allowance: 64,
        today: today,
        days: [_day(DateTime(2026, 3, 1), LeaveType.rnd)],
      );

      expect(balance.nextPlanned, isNull);
      expect(balance.usedFraction, closeTo(1 / 8, 1e-9));
    });

    test('clamps fractions when over allowance', () {
      final balance = LeaveBalance.compute(
        type: LeaveType.rnd,
        allowance: 8,
        today: today,
        days: [
          _day(DateTime(2026, 3, 2), LeaveType.rnd),
          _day(DateTime(2026, 3, 3), LeaveType.rnd),
        ],
      );

      expect(balance.remaining, -8);
      expect(balance.bookedFraction, 1);
      expect(balance.usedFraction, 1);
    });

    test('handles a zero allowance', () {
      final balance = LeaveBalance.compute(
        type: LeaveType.vacation,
        allowance: 0,
        today: today,
        days: const [],
      );

      expect(balance.bookedFraction, 0);
      expect(balance.remaining, 0);
    });
  });

  group('datesInRange', () {
    test('skips weekends by default', () {
      final dates = datesInRange(
        DateTime(2026, 12, 18),
        DateTime(2026, 12, 22),
      );

      expect(dates, [
        DateTime(2026, 12, 18),
        DateTime(2026, 12, 21),
        DateTime(2026, 12, 22),
      ]);
    });

    test('includes weekends when asked and ignores time of day', () {
      final dates = datesInRange(
        DateTime(2026, 12, 18, 13),
        DateTime(2026, 12, 20, 9),
        skipWeekends: false,
      );

      expect(dates, hasLength(3));
      expect(dates.last, DateTime(2026, 12, 20));
    });

    test('skips excluded dates such as public holidays', () {
      final dates = datesInRange(
        DateTime(2026, 12, 24),
        DateTime(2026, 12, 28),
        excluded: {DateTime(2026, 12, 25)},
      );

      expect(dates, [DateTime(2026, 12, 24), DateTime(2026, 12, 28)]);
    });

    test('returns nothing for a reversed range', () {
      expect(datesInRange(DateTime(2026, 1, 2), DateTime(2026, 1, 1)), isEmpty);
    });
  });

  test('leave types round-trip through storage values', () {
    for (final type in LeaveType.values) {
      expect(LeaveType.fromStorageValue(type.storageValue), type);
    }
    expect(LeaveType.fromStorageValue('unknown'), LeaveType.vacation);
    expect(leaveDayId(DateTime(2026, 3, 7)), '2026-03-07');
  });
}
