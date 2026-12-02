import 'leave_allowance.dart';
import 'leave_day.dart';

abstract interface class LeaveRepository {
  /// Allowance for [year], or `null` when it has not been configured yet.
  /// Allowances saved in days (before leave was kept in hours) are
  /// converted with [hoursPerDay].
  Stream<LeaveAllowance?> watchAllowance(
    int year, {
    required double hoursPerDay,
  });

  Future<void> saveAllowance(LeaveAllowance allowance);

  /// Booked dates of [year]. Bookings without hours (made before leave was
  /// kept in hours) count as [hoursPerDay].
  Stream<List<LeaveDay>> watchLeaveDays(
    int year, {
    required double hoursPerDay,
  });

  /// Books [hours] of [type] on each of [dates]. Dates that are already
  /// booked are overwritten.
  Future<void> bookDays({
    required LeaveType type,
    required List<DateTime> dates,
    required double hours,
    String? note,
  });

  Future<void> removeDay(DateTime date);
}
