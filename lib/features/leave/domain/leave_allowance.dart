import 'leave_day.dart';

/// Yearly leave allowance, expressed in days.
class LeaveAllowance {
  const LeaveAllowance({
    required this.year,
    required this.vacationDays,
    required this.rndDays,
    this.hoursPerDay = 8,
  });

  final int year;
  final double vacationDays;
  final double rndDays;
  final double hoursPerDay;

  double daysFor(LeaveType type) => switch (type) {
    LeaveType.vacation => vacationDays,
    LeaveType.rnd => rndDays,
  };
}
