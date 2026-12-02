import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/leave/domain/leave_allowance.dart';
import 'package:tempo/features/leave/domain/leave_day.dart';

void main() {
  test('adds carry-over to the vacation allowance only', () {
    const allowance = LeaveAllowance(
      year: 2026,
      vacationDays: 28,
      rndDays: 8,
      carryOverDays: 2,
    );

    expect(allowance.daysFor(LeaveType.vacation), 30);
    expect(allowance.daysFor(LeaveType.rnd), 8);
  });
}
