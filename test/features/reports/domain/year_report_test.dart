import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/clients/domain/client.dart';
import 'package:tempo/features/leave/domain/leave_day.dart';
import 'package:tempo/features/reports/domain/entries_csv.dart';
import 'package:tempo/features/reports/domain/year_report.dart';
import 'package:tempo/features/settings/domain/user_settings.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';
import 'package:tempo/features/work/domain/assignment.dart';
import 'package:tempo/features/work/domain/project.dart';

final _t = DateTime(2026);
final _clients = [
  Client(id: 'c1', name: 'Acme', createdAt: _t, updatedAt: _t),
  Client(id: 'c2', name: 'Globex', createdAt: _t, updatedAt: _t),
];
final _projects = [
  Project(
    id: 'p1',
    clientId: 'c1',
    name: 'Gateway',
    isArchived: false,
    createdAt: _t,
    updatedAt: _t,
  ),
  Project(
    id: 'p2',
    clientId: 'c2',
    name: 'Portal',
    isArchived: false,
    createdAt: _t,
    updatedAt: _t,
  ),
];
final _assignments = [
  Assignment(
    id: 'a1',
    projectId: 'p1',
    name: 'Backend',
    isBillable: true,
    isArchived: false,
    createdAt: _t,
    updatedAt: _t,
  ),
  Assignment(
    id: 'a2',
    projectId: 'p2',
    name: 'Internal',
    isBillable: false,
    isArchived: false,
    createdAt: _t,
    updatedAt: _t,
  ),
];

var _ids = 0;
TimeEntry _entry(
  DateTime start,
  double hours, {
  String assignment = 'a1',
  TimeEntryType type = TimeEntryType.worked,
  String? description,
}) => TimeEntry(
  id: 'e${_ids++}',
  assignmentId: assignment,
  startedAt: start,
  endedAt: start.add(Duration(minutes: (hours * 60).round())),
  type: type,
  description: description,
  createdAt: start,
  updatedAt: start,
);

LeaveDay _leave(DateTime date, {double hours = 8}) => LeaveDay(
  id: '',
  date: date,
  type: LeaveType.vacation,
  hours: hours,
  createdAt: date,
  updatedAt: date,
);

YearReport _report({
  required List<TimeEntry> entries,
  List<LeaveDay> leave = const [],
  Set<DateTime> holidays = const {},
  DateTime? today,
  int year = 2026,
}) => YearReport.compute(
  year: year,
  today: today ?? DateTime(2026, 1, 9, 12),
  entries: entries,
  assignments: _assignments,
  projects: _projects,
  clients: _clients,
  leaveDays: leave,
  holidays: holidays,
  settings: const UserSettings(),
);

void main() {
  group('YearReport', () {
    test('sums hours per month against expected hours', () {
      final report = _report(
        entries: [
          _entry(DateTime(2026, 1, 5, 9), 8),
          _entry(DateTime(2026, 1, 6, 9), 7.5),
          _entry(DateTime(2026, 2, 2, 9), 8),
          _entry(DateTime(2025, 12, 31, 9), 8),
        ],
        holidays: {DateTime(2026, 1, 1)},
      );

      expect(report.months, hasLength(12));
      expect(report.months[0].loggedHours, 15.5);
      // January 2026: 22 weekdays minus New Year's Day.
      expect(report.months[0].expectedHours, 21 * 8);
      expect(report.months[1].loggedHours, 8);
      expect(report.totalHours, 23.5);
      expect(report.daysWorked, 3);
      expect(report.averageDay, closeTo(23.5 / 3, 1e-9));
    });

    test('counts overtime up to today, excluding holidays', () {
      // Today Fri 9 Jan: working days 2, 5, 6, 7, 8, 9 (1 Jan is a holiday).
      final report = _report(
        entries: [
          for (final day in [2, 5, 6, 7, 8, 9])
            _entry(DateTime(2026, 1, day, 9), 9),
          // Future entries don't count towards overtime yet.
          _entry(DateTime(2026, 1, 12, 9), 8),
        ],
        holidays: {DateTime(2026, 1, 1)},
      );

      expect(report.overtimeHours, 6 * 9 - 6 * 8);
      expect(report.overtimeUntil, DateTime(2026, 1, 9));
      // January is compared up to today; later months haven't started.
      expect(report.months[0].expectedSoFarHours, 6 * 8);
      expect(report.months[0].expectedHours, 21 * 8);
      expect(report.months[1].difference, isNull);
    });

    test('month differences add up to the overtime', () {
      final report = _report(
        entries: [
          _entry(DateTime(2026, 1, 5, 9), 10),
          _entry(DateTime(2026, 2, 2, 9), 8),
          _entry(DateTime(2026, 3, 3, 9), 6),
        ],
        leave: [_leave(DateTime(2026, 2, 3))],
        today: DateTime(2026, 3, 3, 18),
      );
      final sum = report.months.fold<double>(
        0,
        (total, month) => total + (month.difference ?? 0),
      );

      expect(sum, closeTo(report.overtimeHours, 1e-9));
    });

    test('counts booked leave hours, minus matching absence entries', () {
      final report = _report(
        entries: [
          // Imported PTO: its leave booking isn't counted again.
          _entry(DateTime(2026, 1, 5, 9), 8, type: TimeEntryType.pto),
          // Half a day worked next to half a day of leave.
          _entry(DateTime(2026, 1, 7, 9), 4),
        ],
        leave: [
          _leave(DateTime(2026, 1, 5)),
          _leave(DateTime(2026, 1, 6)),
          _leave(DateTime(2026, 1, 7), hours: 4),
          _leave(DateTime(2026, 1, 10)), // Saturday: ignored
        ],
        today: DateTime(2026, 1, 7, 18),
      );

      expect(report.months[0].loggedHours, 12);
      expect(report.months[0].leaveHours, 12);
      expect(report.months[0].totalHours, 24);
      // Working days 1, 2, 5, 6, 7 (no holidays given) = 40h expected.
      expect(report.overtimeHours, 24 - 40);
    });

    test('compares with the same period last year', () {
      final report = _report(
        entries: [
          _entry(DateTime(2026, 1, 5, 9), 12),
          _entry(DateTime(2025, 1, 6, 9), 8),
          // After 9 Jan last year: outside the comparison period.
          _entry(DateTime(2025, 3, 3, 9), 8),
        ],
      );

      expect(report.previousPeriodHours, 8);
      expect(report.changeFromPreviousPeriod, closeTo(0.5, 1e-9));
      expect(
        _report(
          entries: [_entry(DateTime(2026, 1, 5, 9), 8)],
        ).changeFromPreviousPeriod,
        isNull,
      );
    });

    test('uses work hours for billable share and breakdowns', () {
      final report = _report(
        entries: [
          _entry(DateTime(2026, 1, 5, 9), 6),
          _entry(DateTime(2026, 1, 6, 9), 2, assignment: 'a2'),
          // PTO logged on a billable assignment is not billable work.
          _entry(DateTime(2026, 1, 7, 9), 8, type: TimeEntryType.pto),
        ],
      );

      expect(report.workHours, 8);
      expect(report.billableHours, 6);
      expect(report.billableShare, 0.75);
      expect(report.byClient.map((s) => (s.label, s.hours)), [
        ('Acme', 6.0),
        ('Globex', 2.0),
      ]);
      expect(report.byAssignment.first.label, 'Backend');
      expect(report.byAssignment.first.detail, 'Gateway');
    });

    test('folds small shares into Other', () {
      final report = YearReport.compute(
        year: 2026,
        today: DateTime(2026, 6, 1),
        entries: [
          _entry(DateTime(2026, 1, 5, 9), 5),
          _entry(DateTime(2026, 1, 6, 9), 3, assignment: 'a2'),
          _entry(DateTime(2026, 1, 7, 9), 1, assignment: 'gone'),
        ],
        assignments: _assignments,
        projects: _projects,
        clients: _clients,
        leaveDays: const [],
        holidays: const {},
        settings: const UserSettings(),
        maxBreakdownRows: 2,
      );

      expect(report.byAssignment.map((s) => (s.label, s.hours)), [
        ('Backend', 5.0),
        ('Other', 4.0),
      ]);
      expect(report.byAssignment.last.detail, '2 more');
    });
  });

  group('entriesCsv', () {
    test('writes one row per completed entry with escaping', () {
      final csv = entriesCsv(
        year: 2026,
        entries: [
          _entry(
            DateTime(2026, 3, 2, 9),
            1.5,
            description: 'Review "API", part 2',
          ),
          _entry(DateTime(2026, 3, 1, 9), 2, description: '=SUM(A1)'),
          _entry(DateTime(2025, 3, 1, 9), 2),
          TimeEntry(
            id: 'running',
            assignmentId: 'a1',
            startedAt: DateTime(2026, 3, 3, 9),
            createdAt: _t,
            updatedAt: _t,
          ),
        ],
        assignments: _assignments,
        projects: _projects,
        clients: _clients,
      );
      final lines = csv.trim().split('\r\n');

      expect(lines, hasLength(3));
      expect(
        lines[0],
        'Date,Start,End,Hours,Type,Assignment,Project,Client,Billable,'
        'Description',
      );
      expect(
        lines[1],
        "2026-03-01,09:00,11:00,2.00,Worked,Backend,Gateway,Acme,yes,'=SUM(A1)",
      );
      expect(
        lines[2],
        '2026-03-02,09:00,10:30,1.50,Worked,Backend,Gateway,Acme,yes,'
        '"Review ""API"", part 2"',
      );
    });
  });
}
