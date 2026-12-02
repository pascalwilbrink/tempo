import '../../time_tracking/domain/time_entry.dart';

double _hours(TimeEntry entry) =>
    entry.duration.inSeconds / Duration.secondsPerHour;

/// Hours of entries starting on or after [from] and before [until].
double hoursBetween(List<TimeEntry> entries, DateTime from, DateTime until) =>
    entries
        .where(
          (e) => !e.startedAt.isBefore(from) && e.startedAt.isBefore(until),
        )
        .fold(0, (sum, e) => sum + _hours(e));

/// Monday (midnight) of the week containing [date].
DateTime weekStart(DateTime date) =>
    DateTime(date.year, date.month, date.day - (date.weekday - 1));

/// Hours per day for the seven days from [monday].
List<double> hoursByDay(List<TimeEntry> entries, DateTime monday) => [
  for (var i = 0; i < 7; i++)
    hoursBetween(
      entries,
      DateTime(monday.year, monday.month, monday.day + i),
      DateTime(monday.year, monday.month, monday.day + i + 1),
    ),
];

/// Hours in [month] up to and including day [day], and the same days of
/// the previous month (clamped to its length), for a fair comparison.
(double current, double previous) monthToDate(
  List<TimeEntry> entries,
  DateTime today,
) {
  final start = DateTime(today.year, today.month);
  final end = DateTime(today.year, today.month, today.day + 1);
  final previousStart = DateTime(today.year, today.month - 1);
  final previousLength = DateTime(today.year, today.month, 0).day;
  final previousEnd = DateTime(
    today.year,
    today.month - 1,
    (today.day < previousLength ? today.day : previousLength) + 1,
  );
  return (
    hoursBetween(entries, start, end),
    hoursBetween(entries, previousStart, previousEnd),
  );
}

/// Hours grouped by [keyOf] for entries in [from]..[until], largest first.
/// Keeps [maxSlices] groups, folding the rest into one with key `null`.
List<(String? key, double hours)> distribution(
  Iterable<TimeEntry> entries, {
  required String Function(TimeEntry) keyOf,
  required DateTime from,
  required DateTime until,
  int maxSlices = 5,
}) {
  final totals = <String, double>{};
  for (final entry in entries) {
    if (entry.startedAt.isBefore(from) || !entry.startedAt.isBefore(until)) {
      continue;
    }
    final key = keyOf(entry);
    totals[key] = (totals[key] ?? 0) + _hours(entry);
  }
  final sorted = totals.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  if (sorted.length <= maxSlices) {
    return [for (final e in sorted) (e.key, e.value)];
  }
  final kept = sorted.take(maxSlices - 1);
  final rest = sorted
      .skip(maxSlices - 1)
      .fold<double>(0, (s, e) => s + e.value);
  return [for (final e in kept) (e.key, e.value), (null, rest)];
}
