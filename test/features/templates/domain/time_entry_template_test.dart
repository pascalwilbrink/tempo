import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/templates/domain/time_entry_template.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';

void main() {
  group('TimeEntryTemplate', () {
    test('formats its time range using a 24-hour clock', () {
      const template = TimeEntryTemplate(
        id: 'template-1',
        name: 'Standard workday',
        startMinute: 8 * 60 + 30,
        endMinute: 17 * 60,
        type: TimeEntryType.worked,
      );

      expect(template.timeRange, '08:30 – 17:00');
    });

    test('supports optional notes and all time entry types', () {
      const template = TimeEntryTemplate(
        id: 'template-2',
        name: 'Training',
        startMinute: 9 * 60,
        endMinute: 12 * 60,
        notes: 'Internal workshop',
        type: TimeEntryType.training,
      );

      expect(template.notes, 'Internal workshop');
      expect(template.type, TimeEntryType.training);
    });
  });
}
