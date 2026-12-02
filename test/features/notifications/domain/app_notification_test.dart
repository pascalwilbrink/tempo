import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/leave/domain/leave_allowance.dart';
import 'package:tempo/features/leave/domain/leave_day.dart';
import 'package:tempo/features/notifications/domain/app_notification.dart';
import 'package:tempo/features/settings/domain/user_settings.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';
import 'package:tempo/features/work/domain/assignment.dart';

final _t = DateTime(2026);
// Thursday 3 December 2026, 18:00.
final _now = DateTime(2026, 12, 3, 18);
const _allowance = LeaveAllowance(year: 2026, vacationHours: 200, rndHours: 40);

TimeEntry _entry(
  String id,
  DateTime start, {
  Duration? length,
  String a = 'a1',
}) => TimeEntry(
  id: id,
  assignmentId: a,
  startedAt: start,
  endedAt: length == null ? null : start.add(length),
  createdAt: _t,
  updatedAt: _t,
);

Assignment _assignment(double? budget, {bool archived = false}) => Assignment(
  id: 'a1',
  projectId: 'p1',
  name: 'Backend',
  isBillable: true,
  budgetHours: budget,
  isArchived: archived,
  createdAt: _t,
  updatedAt: _t,
);

List<AppNotification> _build({
  List<TimeEntry> entries = const [],
  List<Assignment> assignments = const [],
  UserSettings settings = const UserSettings(),
  Set<DateTime> holidays = const {},
  List<LeaveDay> leave = const [],
  LeaveAllowance? allowance = _allowance,
  bool? previousTimesheetGenerated,
}) => buildNotifications(
  now: _now,
  entries: entries,
  assignments: assignments,
  settings: settings,
  holidays: holidays,
  leaveDays: leave,
  allowance: allowance,
  allowanceLoaded: true,
  previousTimesheetGenerated: previousTimesheetGenerated,
);

final _fullMonth = [
  for (final day in [1, 2, 3])
    _entry(
      'd$day',
      DateTime(2026, 12, day, 9),
      length: const Duration(hours: 8),
    ),
];

void main() {
  test('is empty when everything is in order', () {
    expect(_build(entries: _fullMonth), isEmpty);
  });

  test('flags a timer running for ten hours or more', () {
    final list = _build(
      entries: [
        ..._fullMonth,
        _entry('run', _now.subtract(const Duration(hours: 11))),
      ],
    );

    expect(list.single.title, 'Timer running for 11h');
    expect(list.single.route, '/time-tracking');
  });

  test('lists earlier workdays without entries or leave', () {
    final list = _build(
      entries: [
        _entry(
          'd3',
          DateTime(2026, 12, 3, 9),
          length: const Duration(hours: 8),
        ),
      ],
      leave: [
        LeaveDay(
          id: '',
          date: DateTime(2026, 12, 2),
          type: LeaveType.vacation,
          hours: 8,
          createdAt: _t,
          updatedAt: _t,
        ),
      ],
    );

    expect(list.single.title, '1 workday missing this month');
    expect(list.single.detail, 'Tue 1');
    expect(list.single.route, '/timesheets');
  });

  test('skips holidays and today when counting missing days', () {
    final list = _build(
      entries: [
        _entry(
          'd2',
          DateTime(2026, 12, 2, 9),
          length: const Duration(hours: 8),
        ),
      ],
      holidays: {DateTime(2026, 12, 1)},
    );

    expect(list.where((n) => n.id.startsWith('missing')), isEmpty);
  });

  test('reminds when nothing is logged today after the reminder time', () {
    final list = _build(
      entries: _fullMonth.take(2).toList(),
      settings: const UserSettings(
        reminderEnabled: true,
        reminderMinute: 17 * 60,
      ),
    );

    expect(list.map((n) => n.id), ['not-logged-today']);
  });

  test('warns about assignments near or over budget', () {
    final near = _build(entries: _fullMonth, assignments: [_assignment(25)]);
    expect(near.single.title, 'Backend is at 96% of budget');
    expect(near.single.level, NotificationLevel.info);

    final over = _build(entries: _fullMonth, assignments: [_assignment(20)]);
    expect(over.single.title, 'Backend is over budget');
    expect(over.single.detail, '24h of 20h logged');
    expect(over.single.level, NotificationLevel.attention);

    expect(
      _build(
        entries: _fullMonth,
        assignments: [_assignment(20, archived: true)],
      ),
      isEmpty,
    );
  });

  test('suggests setting up a missing leave allowance, after the rest', () {
    final list = _build(
      entries: [
        _entry('run', _now.subtract(const Duration(hours: 12))),
        ..._fullMonth,
      ],
      allowance: null,
    );

    expect(list.map((n) => n.id), ['timer-run', 'allowance-2026']);
  });

  test('asks for last month\'s timesheet until it is generated', () {
    final november = [
      ..._fullMonth,
      _entry(
        'nov',
        DateTime(2026, 11, 30, 9),
        length: const Duration(hours: 8),
      ),
    ];

    final missing = _build(
      entries: november,
      previousTimesheetGenerated: false,
    );
    expect(missing.single.id, 'timesheet-2026-11');
    expect(missing.single.title, 'Generate your November timesheet');
    expect(missing.single.route, '/timesheets?month=2026-11');

    expect(
      _build(entries: november, previousTimesheetGenerated: true),
      isEmpty,
    );
    // Unknown while the files load, and nothing to do for an empty month.
    expect(_build(entries: november), isEmpty);
    expect(
      _build(entries: _fullMonth, previousTimesheetGenerated: false),
      isEmpty,
    );
  });
}
