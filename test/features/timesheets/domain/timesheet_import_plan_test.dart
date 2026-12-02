import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';
import 'package:tempo/features/timesheets/domain/imported_timesheet.dart';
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
}
