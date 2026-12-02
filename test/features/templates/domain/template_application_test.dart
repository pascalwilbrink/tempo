import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/templates/domain/template_application.dart';
import 'package:tempo/features/templates/domain/time_entry_template.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';

void main() {
  test('creates the entry for a date from the template times', () {
    const template = TimeEntryTemplate(
      id: 't1',
      name: 'Course day',
      startMinute: 8 * 60 + 30,
      endMinute: 16 * 60 + 30,
      notes: 'Flutter course',
      type: TimeEntryType.training,
    );

    final entry = entryFromTemplate(
      template,
      date: DateTime(2026, 12, 2, 15, 12),
      assignmentId: 'a1',
    );

    expect(entry.assignmentId, 'a1');
    expect(entry.startedAt, DateTime(2026, 12, 2, 8, 30));
    expect(entry.endedAt, DateTime(2026, 12, 2, 16, 30));
    expect(entry.description, 'Flutter course');
    expect(entry.type, TimeEntryType.training);
    expect(template.duration, const Duration(hours: 8));
  });

  test('formats weekday sets compactly', () {
    expect(formatWeekdays({1, 2, 3, 4}), 'Mon–Thu');
    expect(formatWeekdays({5}), 'Fri');
    expect(formatWeekdays({1, 2}), 'Mon, Tue');
    expect(formatWeekdays({1, 3, 4, 5}), 'Mon, Wed–Fri');
    expect(formatWeekdays({1, 2, 3, 4, 5, 6, 7}), 'Every day');
    expect(formatWeekdays({}), '');
  });
}
