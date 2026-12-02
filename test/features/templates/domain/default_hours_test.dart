import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/templates/domain/default_hours.dart';
import 'package:tempo/features/templates/domain/time_entry_template.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';
import 'package:tempo/features/work/domain/assignment.dart';

final _t = DateTime(2026);
// Wednesday 2 December 2026, 17:30.
final _now = DateTime(2026, 12, 2, 17, 30);

const _office = TimeEntryTemplate(
  id: 'office',
  name: 'Office day',
  startMinute: 9 * 60,
  endMinute: 17 * 60,
  notes: 'Gateway work',
  assignmentId: 'a1',
);

Assignment _assignment({bool archived = false}) => Assignment(
  id: 'a1',
  projectId: 'p1',
  name: 'Backend',
  isBillable: true,
  isArchived: archived,
  createdAt: _t,
  updatedAt: _t,
);

DefaultHoursDecision _decide({
  Map<int, String> defaults = const {3: 'office'},
  List<TimeEntryTemplate> templates = const [_office],
  List<Assignment>? assignments,
  List<TimeEntry> entries = const [],
}) => decideDefaultHours(
  now: _now,
  weekdayDefaults: defaults,
  templates: templates,
  assignments: assignments ?? [_assignment()],
  entries: entries,
);

void main() {
  test('logs the weekday\'s default template on its assignment', () {
    final decision = _decide() as LogDefaultHours;

    expect(decision.assignment.name, 'Backend');
    expect(decision.hours, 8);
    expect(decision.entry.assignmentId, 'a1');
    expect(decision.entry.startedAt, DateTime(2026, 12, 2, 9));
    expect(decision.entry.endedAt, DateTime(2026, 12, 2, 17));
    expect(decision.entry.description, 'Gateway work');
  });

  test('explains when there is no default template for the day', () {
    expect(
      (_decide(defaults: const {1: 'office'}) as CannotLogDefaultHours).message,
      'No default template for Wednesday. Set one in Templates.',
    );
    expect(_decide(templates: const []), isA<CannotLogDefaultHours>());
  });

  test('needs an active assignment on the template', () {
    const noAssignment = TimeEntryTemplate(
      id: 'office',
      name: 'Office day',
      startMinute: 540,
      endMinute: 1020,
    );
    expect(
      (_decide(templates: const [noAssignment]) as CannotLogDefaultHours)
          .message,
      '“Office day” has no active assignment. Open Tempo to log it.',
    );
    expect(
      _decide(assignments: [_assignment(archived: true)]),
      isA<CannotLogDefaultHours>(),
    );
  });

  test('doesn\'t log twice on a day that already has time', () {
    final logged = TimeEntry(
      id: 'e1',
      assignmentId: 'a1',
      startedAt: DateTime(2026, 12, 2, 9),
      endedAt: DateTime(2026, 12, 2, 10),
      createdAt: _t,
      updatedAt: _t,
    );
    expect(
      (_decide(entries: [logged]) as CannotLogDefaultHours).message,
      'Time is already logged today.',
    );
  });
}
