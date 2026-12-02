import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/clients/domain/client_stats.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';
import 'package:tempo/features/work/domain/assignment.dart';
import 'package:tempo/features/work/domain/project.dart';

final _t = DateTime(2026);

Project _p(String id, String client) => Project(
  id: id,
  clientId: client,
  name: id,
  isArchived: false,
  createdAt: _t,
  updatedAt: _t,
);

Assignment _a(String id, String project, {bool archived = false}) => Assignment(
  id: id,
  projectId: project,
  name: id,
  isBillable: true,
  isArchived: archived,
  createdAt: _t,
  updatedAt: _t,
);

TimeEntry _e(String assignment, DateTime start, double hours) => TimeEntry(
  id: '$assignment$start',
  assignmentId: assignment,
  startedAt: start,
  endedAt: start.add(Duration(minutes: (hours * 60).round())),
  createdAt: start,
  updatedAt: start,
);

void main() {
  test('counts projects, active assignments and hours per client', () {
    final stats = ClientStats.forClients(
      projects: [_p('p1', 'c1'), _p('p2', 'c1'), _p('p3', 'c2')],
      assignments: [
        _a('a1', 'p1'),
        _a('a2', 'p2'),
        _a('a3', 'p2', archived: true),
        _a('a4', 'p3'),
      ],
      entries: [
        _e('a1', DateTime(2026, 12, 1, 9), 8),
        _e('a3', DateTime(2026, 6, 1, 9), 4), // archived still counts hours
        _e('a4', DateTime(2026, 11, 3, 9), 6),
        _e('gone', DateTime(2026, 12, 1, 9), 5), // unknown assignment
      ],
      today: DateTime(2026, 12, 2),
    );

    expect(stats['c1']!.projectIds, {'p1', 'p2'});
    expect(stats['c1']!.activeAssignments, 2);
    expect(stats['c1']!.totalHours, 12);
    expect(stats['c1']!.monthHours, 8);
    expect(stats['c1']!.lastEntry, DateTime(2026, 12, 1, 9));
    expect(stats['c2']!.monthHours, 0);
    expect(stats['c3'], isNull);
  });

  test('makes initials from client names', () {
    expect(clientInitials('Northstar Labs'), 'NL');
    expect(clientInitials('Studio Parallel Design'), 'SP');
    expect(clientInitials('acme'), 'AC');
    expect(clientInitials('X'), 'X');
    expect(clientInitials('  '), '?');
  });
}
