import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';

void main() {
  test('calculates elapsed duration for a completed time entry', () {
    final startedAt = DateTime(2026, 12, 1, 9);
    final entry = TimeEntry(
      id: 'entry-1',
      assignmentId: 'assignment-1',
      startedAt: startedAt,
      endedAt: startedAt.add(const Duration(hours: 2, minutes: 30)),
      createdAt: startedAt,
      updatedAt: startedAt,
    );

    expect(entry.isRunning, isFalse);
    expect(entry.duration, const Duration(hours: 2, minutes: 30));
    expect(entry.type, TimeEntryType.worked);
  });

  test('identifies a running time entry', () {
    final startedAt = DateTime(2026, 12, 1, 9);
    final entry = TimeEntry(
      id: 'entry-2',
      assignmentId: 'assignment-1',
      startedAt: startedAt,
      createdAt: startedAt,
      updatedAt: startedAt,
    );

    expect(entry.isRunning, isTrue);
    expect(entry.endedAt, isNull);
  });

  test('maps every supported type to its Firestore value', () {
    expect(TimeEntryType.worked.storageValue, 'worked');
    expect(TimeEntryType.overtime.storageValue, 'overtime');
    expect(TimeEntryType.sickLeave.storageValue, 'sick_leave');
    expect(TimeEntryType.pto.storageValue, 'pto');
    expect(TimeEntryType.publicHoliday.storageValue, 'public_holiday');
    expect(TimeEntryType.available.storageValue, 'available');
    expect(TimeEntryType.training.storageValue, 'training');
    expect(TimeEntryType.other.storageValue, 'other');
    expect(TimeEntryType.standby.storageValue, 'standby');
  });

  test('defaults unknown or missing stored types to worked', () {
    expect(TimeEntryType.fromStorageValue(null), TimeEntryType.worked);
    expect(TimeEntryType.fromStorageValue('legacy'), TimeEntryType.worked);
  });
}
