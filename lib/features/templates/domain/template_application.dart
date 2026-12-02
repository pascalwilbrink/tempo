import '../../time_tracking/domain/time_entry_repository.dart';
import 'time_entry_template.dart';

/// The time entry [template] creates on [date], logged on [assignmentId].
NewTimeEntry entryFromTemplate(
  TimeEntryTemplate template, {
  required DateTime date,
  required String assignmentId,
}) {
  final day = DateTime(date.year, date.month, date.day);
  return NewTimeEntry(
    assignmentId: assignmentId,
    startedAt: day.add(Duration(minutes: template.startMinute)),
    endedAt: day.add(Duration(minutes: template.endMinute)),
    description: template.notes,
    type: template.type,
  );
}

const _weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Compact weekday list, joining runs: {1,2,3,4} → "Mon–Thu",
/// {1,3,5} → "Mon, Wed, Fri", {1,2,3,4,5,6,7} → "Every day".
String formatWeekdays(Set<int> weekdays) {
  final days = weekdays.where((d) => d >= 1 && d <= 7).toList()..sort();
  if (days.length == 7) return 'Every day';
  final parts = <String>[];
  var i = 0;
  while (i < days.length) {
    var j = i;
    while (j + 1 < days.length && days[j + 1] == days[j] + 1) {
      j++;
    }
    final start = _weekdayShort[days[i] - 1];
    final end = _weekdayShort[days[j] - 1];
    parts.add(
      j == i
          ? start
          : j == i + 1
          ? '$start, $end'
          : '$start–$end',
    );
    i = j + 1;
  }
  return parts.join(', ');
}
