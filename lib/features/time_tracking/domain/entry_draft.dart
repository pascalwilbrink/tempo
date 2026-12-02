import 'time_entry.dart';

/// Where a new entry on [date] should start: right after the latest
/// completed entry that day, otherwise at [fallbackMinute] (minutes after
/// midnight, e.g. the weekday template's start).
int suggestedStartMinute({
  required DateTime date,
  required List<TimeEntry> entries,
  int fallbackMinute = 9 * 60,
}) {
  final day = DateTime(date.year, date.month, date.day);
  final nextDay = DateTime(date.year, date.month, date.day + 1);
  DateTime? latestEnd;
  for (final entry in entries) {
    final end = entry.endedAt;
    if (end == null) continue;
    if (entry.startedAt.isBefore(day) || !entry.startedAt.isBefore(nextDay)) {
      continue;
    }
    if (latestEnd == null || end.isAfter(latestEnd)) latestEnd = end;
  }
  if (latestEnd == null) return fallbackMinute;
  if (!latestEnd.isBefore(nextDay)) return 24 * 60;
  return latestEnd.hour * 60 + latestEnd.minute;
}

/// Parses hours typed as "7.5", "7,5" or "7:30". Returns null when invalid.
double? parseHours(String text) {
  final value = text.trim();
  final clock = RegExp(r'^(\d{1,2}):([0-5]\d)$').firstMatch(value);
  if (clock != null) {
    return int.parse(clock.group(1)!) + int.parse(clock.group(2)!) / 60;
  }
  return double.tryParse(value.replaceAll(',', '.'));
}

/// Start and end of an entry of [hours] starting at [startMinute] on
/// [date], or null when the hours aren't positive or the entry would run
/// past midnight.
({DateTime start, DateTime end})? entryWindow({
  required DateTime date,
  required int startMinute,
  required double hours,
}) {
  final minutes = (hours * 60).round();
  if (minutes <= 0 || startMinute + minutes > 24 * 60) return null;
  final day = DateTime(date.year, date.month, date.day);
  final start = day.add(Duration(minutes: startMinute));
  return (start: start, end: start.add(Duration(minutes: minutes)));
}
