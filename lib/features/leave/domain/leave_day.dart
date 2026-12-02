enum LeaveType {
  vacation,
  rnd;

  String get label => switch (this) {
    vacation => 'Vacation',
    rnd => 'R&D days',
  };

  String get shortLabel => switch (this) {
    vacation => 'Vacation',
    rnd => 'R&D',
  };

  String get storageValue => name;

  static LeaveType fromStorageValue(String? value) => switch (value) {
    'rnd' => LeaveType.rnd,
    _ => LeaveType.vacation,
  };
}

/// A booked date of leave, with the hours taken off that day. Each
/// calendar date holds at most one booking.
class LeaveDay {
  const LeaveDay({
    required this.id,
    required this.date,
    required this.type,
    required this.hours,
    this.note,
    required this.createdAt,
    required this.updatedAt,
    this.importId,
  });

  final String id;

  /// Local calendar date (time component is always midnight).
  final DateTime date;
  final LeaveType type;

  /// Hours of leave on this date (e.g. 4 for a half day). Bookings made
  /// before leave was kept in hours count as a full day at the current
  /// hours per day.
  final double hours;
  final String? note;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// The imported timesheet that booked this day, if any. Booking the date
  /// by hand clears it.
  final String? importId;
}

/// Strips the time component, keeping the local calendar date.
DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

/// Stable document id for a calendar date, e.g. `2026-12-21`.
String leaveDayId(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)}';
}

/// Every date from [start] to [end] (inclusive), optionally skipping
/// Saturdays and Sundays, and always skipping [excluded] dates (midnight).
List<DateTime> datesInRange(
  DateTime start,
  DateTime end, {
  bool skipWeekends = true,
  Set<DateTime> excluded = const {},
}) {
  final first = dateOnly(start);
  final last = dateOnly(end);
  if (last.isBefore(first)) return const [];
  final dates = <DateTime>[];
  for (
    var day = first;
    !day.isAfter(last);
    day = DateTime(day.year, day.month, day.day + 1)
  ) {
    if (skipWeekends && day.weekday >= DateTime.saturday) continue;
    if (excluded.contains(day)) continue;
    dates.add(day);
  }
  return dates;
}
