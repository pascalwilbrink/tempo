import 'leave_day.dart';

class DateRange {
  const DateRange(this.start, this.end);

  final DateTime start;
  final DateTime end;

  @override
  bool operator ==(Object other) =>
      other is DateRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'DateRange($start, $end)';
}

/// Balance of one leave type for one year.
///
/// [used] counts booked days up to and including today, [planned] counts
/// booked days after today. Both are deducted from [remaining].
class LeaveBalance {
  const LeaveBalance({
    required this.type,
    required this.allowance,
    required this.used,
    required this.planned,
    required this.hoursPerDay,
    this.nextPlanned,
  });

  factory LeaveBalance.compute({
    required LeaveType type,
    required double allowance,
    required Iterable<LeaveDay> days,
    required DateTime today,
    double hoursPerDay = 8,
  }) {
    final todayDate = dateOnly(today);
    final dates =
        days
            .where((day) => day.type == type)
            .map((day) => day.date)
            .toSet()
            .toList()
          ..sort();
    final used = dates.where((date) => !date.isAfter(todayDate)).length;
    final future = dates.where((date) => date.isAfter(todayDate)).toList();
    return LeaveBalance(
      type: type,
      allowance: allowance,
      used: used,
      planned: future.length,
      hoursPerDay: hoursPerDay,
      nextPlanned: _firstBlock(future),
    );
  }

  final LeaveType type;
  final double allowance;
  final int used;
  final int planned;
  final double hoursPerDay;

  /// The first upcoming block of consecutive leave days. Weekends between
  /// booked days do not break a block (Fri + Mon is one block).
  final DateRange? nextPlanned;

  int get booked => used + planned;

  double get remaining => allowance - booked;

  double get remainingHours => remaining * hoursPerDay;

  /// Fraction of the allowance booked (used + planned), clamped to 0..1.
  double get bookedFraction =>
      allowance <= 0 ? 0 : (booked / allowance).clamp(0, 1).toDouble();

  /// Fraction of the allowance already used, clamped to 0..1.
  double get usedFraction =>
      allowance <= 0 ? 0 : (used / allowance).clamp(0, 1).toDouble();

  static DateRange? _firstBlock(List<DateTime> sortedFuture) {
    if (sortedFuture.isEmpty) return null;
    final start = sortedFuture.first;
    var end = start;
    for (final date in sortedFuture.skip(1)) {
      if (!_isContinuation(end, date)) break;
      end = date;
    }
    return DateRange(start, end);
  }

  static bool _isContinuation(DateTime previous, DateTime next) {
    for (
      var day = DateTime(previous.year, previous.month, previous.day + 1);
      day.isBefore(next);
      day = DateTime(day.year, day.month, day.day + 1)
    ) {
      if (day.weekday < DateTime.saturday) return false;
    }
    return true;
  }
}
