import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/leave/data/firestore_leave_repository.dart';
import 'package:tempo/features/leave/domain/leave_allowance.dart';
import 'package:tempo/features/leave/domain/leave_day.dart';

void main() {
  test('adds carry-over to the vacation allowance only', () {
    const allowance = LeaveAllowance(
      year: 2026,
      vacationHours: 224,
      rndHours: 64,
      carryOverHours: 12,
    );

    expect(allowance.hoursFor(LeaveType.vacation), 236);
    expect(allowance.hoursFor(LeaveType.rnd), 64);
  });

  group('reading stored allowances', () {
    test('reads hours', () {
      final allowance = FirestoreLeaveRepository.allowanceFromData(2026, {
        'vacationHours': 200.5,
        'rndHours': 40,
        'carryOverHours': 6,
      }, 8);
      expect(allowance?.vacationHours, 200.5);
      expect(allowance?.rndHours, 40);
      expect(allowance?.carryOverHours, 6);
    });

    test('converts allowances saved in days with hours per day', () {
      final allowance = FirestoreLeaveRepository.allowanceFromData(2026, {
        'vacationDays': 25,
        'rndDays': 5,
        'carryOverDays': 1.5,
      }, 7.5);
      expect(allowance?.vacationHours, 187.5);
      expect(allowance?.rndHours, 37.5);
      expect(allowance?.carryOverHours, 11.25);
    });

    test('is null when not configured', () {
      expect(FirestoreLeaveRepository.allowanceFromData(2026, null, 8), isNull);
    });
  });
}
