import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/leave/domain/leave_day.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';
import 'package:tempo/features/timesheets/domain/imported_timesheet.dart';
import 'package:tempo/features/timesheets/domain/timesheet_file.dart';
import 'package:tempo/features/timesheets/domain/timesheet_import_plan.dart';

ImportedTimesheet _sheet(List<ImportedTimesheetDay> days) =>
    ImportedTimesheet(importerId: 'test', year: 2026, month: 8, days: days);

ImportedTimesheetDay _day(
  int day,
  Map<TimeEntryType, double> hours, {
  String? description,
}) => ImportedTimesheetDay(
  date: DateTime(2026, 8, day),
  hours: hours,
  description: description,
);

TimeEntry _existing(DateTime start) => TimeEntry(
  id: 'existing',
  assignmentId: 'other',
  startedAt: start,
  endedAt: start.add(const Duration(hours: 1)),
  createdAt: start,
  updatedAt: start,
);

void main() {
  test('creates one entry per type, back to back from the start time', () {
    final plan = TimesheetImportPlan.build(
      timesheet: _sheet([
        _day(3, {
          TimeEntryType.overtime: 1.5,
          TimeEntryType.worked: 7.5,
        }, description: 'Release'),
      ]),
      assignmentId: 'a1',
      existingEntries: const [],
      startMinute: 8 * 60 + 30,
    );

    expect(plan.entries, hasLength(2));
    final worked = plan.entries[0];
    expect(worked.type, TimeEntryType.worked);
    expect(worked.assignmentId, 'a1');
    expect(worked.startedAt, DateTime(2026, 8, 3, 8, 30));
    expect(worked.endedAt, DateTime(2026, 8, 3, 16));
    expect(worked.description, 'Release');
    final overtime = plan.entries[1];
    expect(overtime.type, TimeEntryType.overtime);
    expect(overtime.startedAt, DateTime(2026, 8, 3, 16));
    expect(overtime.endedAt, DateTime(2026, 8, 3, 17, 30));
    expect(plan.totalHours, 9);
  });

  test('skips days that already have entries, unless disabled', () {
    final timesheet = _sheet([
      _day(3, {TimeEntryType.worked: 8}),
      _day(4, {TimeEntryType.worked: 8}),
    ]);
    final existing = [_existing(DateTime(2026, 8, 4, 13))];

    final skipping = TimesheetImportPlan.build(
      timesheet: timesheet,
      assignmentId: 'a1',
      existingEntries: existing,
    );
    expect(skipping.entries, hasLength(1));
    expect(skipping.skippedDates, [DateTime(2026, 8, 4)]);

    final all = TimesheetImportPlan.build(
      timesheet: timesheet,
      assignmentId: 'a1',
      existingEntries: existing,
      skipDaysWithEntries: false,
    );
    expect(all.entries, hasLength(2));
    expect(all.skippedDates, isEmpty);
  });

  test('collects PTO days for leave booking, ignoring skipped days', () {
    final plan = TimesheetImportPlan.build(
      timesheet: _sheet([
        _day(3, {TimeEntryType.pto: 8}),
        _day(4, {TimeEntryType.pto: 4, TimeEntryType.worked: 4}),
        _day(5, {TimeEntryType.pto: 8}),
        _day(6, {TimeEntryType.worked: 8}),
      ]),
      assignmentId: 'a1',
      existingEntries: [_existing(DateTime(2026, 8, 5, 9))],
    );

    expect(plan.leaveDates, [DateTime(2026, 8, 3), DateTime(2026, 8, 4)]);
    // Each date books its PTO hours (a half day on the 4th).
    expect(plan.leaveHours, {DateTime(2026, 8, 3): 8, DateTime(2026, 8, 4): 4});
  });

  test('ignores days without hours', () {
    final plan = TimesheetImportPlan.build(
      timesheet: _sheet([_day(3, const {}, description: 'Note only')]),
      assignmentId: 'a1',
      existingEntries: const [],
    );

    expect(plan.entries, isEmpty);
    expect(plan.totalHours, 0);
  });

  group('replacing the previous import', () {
    final previous = TimesheetFile(
      id: 'old-import',
      kind: TimesheetFileKind.imported,
      month: DateTime(2026, 8),
      fileName: 'august.xlsx',
      storagePath: 'users/u/timesheets/2026-08/imported/1-august.xlsx',
      size: 1000,
      sha256: 'abc',
      createdAt: DateTime(2026, 9, 1),
    );

    TimeEntry imported(int day, {bool edited = false}) => TimeEntry(
      id: 'imp-$day',
      assignmentId: 'a1',
      startedAt: DateTime(2026, 8, day, 9),
      endedAt: DateTime(2026, 8, day, 17),
      createdAt: DateTime(2026, 9, 1),
      updatedAt: edited ? DateTime(2026, 9, 2) : DateTime(2026, 9, 1),
      importId: 'old-import',
    );

    LeaveDay leave(int day, {String? importId}) => LeaveDay(
      id: '',
      date: DateTime(2026, 8, day),
      type: LeaveType.vacation,
      hours: 8,
      createdAt: DateTime(2026, 9, 1),
      updatedAt: DateTime(2026, 9, 1),
      importId: importId,
    );

    test('removes the old import and re-imports its days', () {
      final plan = TimesheetImportPlan.build(
        timesheet: _sheet([
          _day(3, {TimeEntryType.worked: 8}),
          _day(4, {TimeEntryType.worked: 8}),
        ]),
        assignmentId: 'a1',
        existingEntries: [imported(3), imported(4, edited: true)],
        replacing: previous,
      );

      expect(plan.replaces, previous);
      expect(plan.entriesToRemove.map((e) => e.id), ['imp-3', 'imp-4']);
      expect(plan.editedEntriesRemoved, 1);
      // Their days are free again, so nothing is skipped.
      expect(plan.entries, hasLength(2));
      expect(plan.skippedDates, isEmpty);
    });

    test('keeps entries added by hand and skips their days', () {
      final manual = _existing(DateTime(2026, 8, 4, 13));
      final plan = TimesheetImportPlan.build(
        timesheet: _sheet([
          _day(3, {TimeEntryType.worked: 8}),
          _day(4, {TimeEntryType.worked: 8}),
        ]),
        assignmentId: 'a1',
        existingEntries: [imported(3), manual],
        replacing: previous,
      );

      expect(plan.entriesToRemove.map((e) => e.id), ['imp-3']);
      expect(plan.skippedDates, [DateTime(2026, 8, 4)]);
      expect(plan.entries, hasLength(1));
    });

    test('rebooks its own leave but leaves manual bookings alone', () {
      final plan = TimesheetImportPlan.build(
        timesheet: _sheet([
          _day(3, {TimeEntryType.pto: 8}),
          _day(4, {TimeEntryType.pto: 8}),
          _day(5, {TimeEntryType.pto: 8}),
        ]),
        assignmentId: 'a1',
        existingEntries: const [],
        replacing: previous,
        existingLeave: [
          leave(3, importId: 'old-import'), // booked by the old import
          leave(4), // booked by hand
          leave(10, importId: 'old-import'), // no longer in the new file
        ],
      );

      expect(plan.leaveDatesToRemove, [
        DateTime(2026, 8, 3),
        DateTime(2026, 8, 10),
      ]);
      expect(plan.leaveDates, [DateTime(2026, 8, 3), DateTime(2026, 8, 5)]);
    });

    test('without a previous import nothing is removed', () {
      final plan = TimesheetImportPlan.build(
        timesheet: _sheet([
          _day(3, {TimeEntryType.pto: 8}),
        ]),
        assignmentId: 'a1',
        existingEntries: [imported(3)],
        existingLeave: [leave(3, importId: 'old-import')],
      );

      expect(plan.replaces, isNull);
      expect(plan.entriesToRemove, isEmpty);
      expect(plan.leaveDatesToRemove, isEmpty);
      // The day has entries and is booked already: skipped, not rebooked.
      expect(plan.skippedDates, [DateTime(2026, 8, 3)]);
      expect(plan.leaveDates, isEmpty);
    });
  });

  test('builds safe, unique storage paths for imports', () {
    expect(
      importStoragePath(
        uid: 'u1',
        month: DateTime(2026, 8, 15),
        fileName: 'Jane Doe 08-2026 (final).xlsx',
        uploadedAt: DateTime(2026, 9, 1, 14, 5, 9),
      ),
      'users/u1/timesheets/2026-08/imported/'
      '20260901T140509-Jane_Doe_08-2026_final_.xlsx',
    );
  });
}
