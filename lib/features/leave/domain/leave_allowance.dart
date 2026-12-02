import 'leave_day.dart';

/// Yearly leave allowance, expressed in days.
class LeaveAllowance {
  const LeaveAllowance({
    required this.year,
    required this.vacationDays,
    required this.rndDays,
    this.carryOverDays = 0,
  });

  final int year;
  final double vacationDays;
  final double rndDays;

  /// Vacation days carried over from the previous year. Added to
  /// [vacationDays] when computing the balance.
  final double carryOverDays;

  double daysFor(LeaveType type) => switch (type) {
    LeaveType.vacation => vacationDays + carryOverDays,
    LeaveType.rnd => rndDays,
  };

  LeaveAllowance copyWith({
    double? vacationDays,
    double? rndDays,
    double? carryOverDays,
  }) => LeaveAllowance(
    year: year,
    vacationDays: vacationDays ?? this.vacationDays,
    rndDays: rndDays ?? this.rndDays,
    carryOverDays: carryOverDays ?? this.carryOverDays,
  );
}
