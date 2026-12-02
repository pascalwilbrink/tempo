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

/// Balance of one leave type for one year, in hours.
///
/// [used] counts booked hours up to and including today, [planned] counts
/// booked hours after today. Both are deducted from [remaining].
class LeaveBalance {
  const LeaveBalance({
    required this.type,
    required this.allowance,
    required this.used,
    required this.planned,
    this.nextPlanned,
  });

  factory LeaveBalance.compute({
    required LeaveType type,
    required double allowance,
    required Iterable<LeaveDay> days,
    required DateTime today,
  }) {
    final todayDate = dateOnly(today);
    final byDate = <DateTime, double>{
      for (final day in days.where((day) => day.type == type))
        dateOnly(day.date): day.hours,
    };
    var used = 0.0;
    var planned = 0.0;
    final future = <DateTime>[];
    byDate.forEach((date, hours) {
      if (date.isAfter(todayDate)) {
        planned += hours;
        future.add(date);
      } else {
        used += hours;
      }
    });
    future.sort();
    return LeaveBalance(
      type: type,
      allowance: allowance,
      used: used,
      planned: planned,
      nextPlanned: _firstBlock(future),
    );
  }

  final LeaveType type;

  /// Allowance in hours (vacation includes carry-over).
  final double allowance;

  /// Hours booked up to and including today.
  final double used;

  /// Hours booked after today.
  final double planned;

  /// The first upcoming block of consecutive leave days. Weekends between
  /// booked days do not break a block (Fri + Mon is one block).
  final DateRange? nextPlanned;

  double get booked => used + planned;

  double get remaining => allowance - booked;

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
