import 'leave_day.dart';

/// Yearly leave allowance, in hours.
class LeaveAllowance {
  const LeaveAllowance({
    required this.year,
    required this.vacationHours,
    required this.rndHours,
    this.carryOverHours = 0,
  });

  final int year;
  final double vacationHours;
  final double rndHours;

  /// Vacation hours carried over from the previous year. Added to
  /// [vacationHours] when computing the balance.
  final double carryOverHours;

  double hoursFor(LeaveType type) => switch (type) {
    LeaveType.vacation => vacationHours + carryOverHours,
    LeaveType.rnd => rndHours,
  };

  LeaveAllowance copyWith({
    double? vacationHours,
    double? rndHours,
    double? carryOverHours,
  }) => LeaveAllowance(
    year: year,
    vacationHours: vacationHours ?? this.vacationHours,
    rndHours: rndHours ?? this.rndHours,
    carryOverHours: carryOverHours ?? this.carryOverHours,
  );
}
