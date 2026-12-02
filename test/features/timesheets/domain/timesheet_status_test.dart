import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/leave/domain/leave_day.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';
import 'package:tempo/features/timesheets/domain/timesheet_file.dart';
import 'package:tempo/features/timesheets/domain/timesheet_status.dart';

final _generatedAt = DateTime(2026, 11, 30, 18);
final _before = DateTime(2026, 11, 20);
final _after = DateTime(2026, 12, 1, 9);

TimeEntry _entry(
  String id,
  int day, {
  String assignment = 'a1',
  TimeEntryType type = TimeEntryType.worked,
  DateTime? created,
  DateTime? updated,
  bool running = false,
}) => TimeEntry(
  id: id,
  assignmentId: assignment,
  startedAt: DateTime(2026, 11, day, 9),
  endedAt: running ? null : DateTime(2026, 11, day, 17),
  type: type,
  createdAt: created ?? _before,
  updatedAt: updated ?? created ?? _before,
);

TimesheetFile _file({
  String id = 'x1',
  TimesheetFileKind kind = TimesheetFileKind.exported,
  TimesheetFileStatus status = TimesheetFileStatus.active,
  DateTime? created,
  int entryCount = 3,
}) => TimesheetFile(
  id: id,
  kind: kind,
  month: DateTime(2026, 11),
  fileName: '$id.xlsx',
  storagePath: 'x/$id.xlsx',
  size: 1,
  sha256: id,
  createdAt: created ?? _generatedAt,
  status: status,
  entryCount: entryCount,
  assignmentId: 'a1',
);

/// The three entries the timesheet was generated from, plus work on another
/// assignment that it never included.
List<TimeEntry> _base() => [
  _entry('e1', 2),
  _entry('e2', 3),
  _entry('sick', 4, assignment: 'a2', type: TimeEntryType.sickLeave),
  _entry('other', 5, assignment: 'a2'),
];

TimesheetStatus _status({
  List<TimesheetFile>? files,
  List<TimeEntry>? entries,
  List<LeaveDay> leave = const [],
}) => TimesheetStatus.compute(
  month: DateTime(2026, 11, 15),
  files: files ?? [_file()],
  entries: entries ?? _base(),
  leaveDays: leave,
);

void main() {
  test('not generated without an active generated timesheet', () {
    final status = _status(
      files: [
        _file(id: 'imp', kind: TimesheetFileKind.imported),
        _file(id: 'old', status: TimesheetFileStatus.superseded),
      ],
    );
    expect(status.state, TimesheetState.notGenerated);
    expect(status.timesheet, isNull);
    expect(status.month, DateTime(2026, 11));
    expect(status.loggedHours, 32);
  });

  test('up to date when nothing it covers changed', () {
    final status = _status(
      entries: [
        ..._base(),
        // Work on another assignment and running timers don't count.
        _entry('later-other', 6, assignment: 'a2', created: _after),
        _entry('running', 7, created: _after, running: true),
      ],
    );
    expect(status.state, TimesheetState.upToDate);
    expect(status.timesheet?.id, 'x1');
  });

  test('out of date after adding or editing entries', () {
    final status = _status(
      entries: [
        _entry('e1', 2, updated: _after), // edited
        _entry('e2', 3),
        _entry('sick', 4, assignment: 'a2', type: TimeEntryType.sickLeave),
        _entry('new', 6, created: _after), // added
      ],
    );
    expect(status.state, TimesheetState.outOfDate);
    expect(status.changedEntries, 2);
    expect(status.removedEntries, 0);
  });

  test('out of date after removing entries', () {
    final status = _status(entries: [_entry('e1', 2)]);
    expect(status.state, TimesheetState.outOfDate);
    expect(status.removedEntries, 2);
    expect(status.changedEntries, 0);
  });

  test('out of date after booking leave in the month', () {
    LeaveDay leave(int month, int day, DateTime updated) => LeaveDay(
      id: '',
      date: DateTime(2026, month, day),
      type: LeaveType.vacation,
      hours: 8,
      createdAt: updated,
      updatedAt: updated,
    );
    expect(
      _status(leave: [leave(11, 10, _before), leave(12, 1, _after)]).state,
      TimesheetState.upToDate,
    );
    final status = _status(leave: [leave(11, 27, _after)]);
    expect(status.state, TimesheetState.outOfDate);
    expect(status.changedLeaveDays, 1);
  });

  test('uses the newest active generated timesheet', () {
    final status = _status(
      files: [
        _file(id: 'older', created: DateTime(2026, 11, 25)),
        _file(id: 'newer'),
      ],
    );
    expect(status.timesheet?.id, 'newer');
    expect(status.state, TimesheetState.upToDate);
  });
}
