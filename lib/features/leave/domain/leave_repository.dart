import 'leave_allowance.dart';
import 'leave_day.dart';

abstract interface class LeaveRepository {
  /// Allowance for [year], or `null` when it has not been configured yet.
  Stream<LeaveAllowance?> watchAllowance(int year);

  Future<void> saveAllowance(LeaveAllowance allowance);

  Stream<List<LeaveDay>> watchLeaveDays(int year);

  /// Books [dates] as [type]. Dates that are already booked are overwritten.
  Future<void> bookDays({
    required LeaveType type,
    required List<DateTime> dates,
    String? note,
  });

  Future<void> removeDay(DateTime date);
}
