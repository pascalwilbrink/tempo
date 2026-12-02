import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';
import 'package:tempo/features/work/domain/assignment_stats.dart';

TimeEntry _e(String assignment, DateTime start, double hours) => TimeEntry(
  id: '$assignment-$start',
  assignmentId: assignment,
  startedAt: start,
  endedAt: start.add(Duration(minutes: (hours * 60).round())),
  createdAt: start,
  updatedAt: start,
);

void main() {
  test('sums total and current-month hours per assignment', () {
    final stats = AssignmentStats.forEntries([
      _e('a1', DateTime(2026, 10, 5, 9), 8),
      _e('a1', DateTime(2026, 12, 1, 9), 6),
      _e('a1', DateTime(2026, 12, 2, 9), 2),
      _e('a2', DateTime(2025, 12, 2, 9), 4), // December last year
    ], today: DateTime(2026, 12, 2));

    expect(stats['a1']!.totalHours, 16);
    expect(stats['a1']!.monthHours, 8);
    expect(stats['a1']!.firstEntry, DateTime(2026, 10, 5, 9));
    expect(stats['a1']!.lastEntry, DateTime(2026, 12, 2, 9));
    expect(stats['a2']!.monthHours, 0);
    expect(stats['missing'], isNull);
  });

  test('reports budget use only when a budget is set', () {
    const stats = AssignmentStats(totalHours: 90);

    expect(stats.budgetUsed(120), 0.75);
    expect(stats.budgetUsed(60), 1.5);
    expect(stats.budgetUsed(null), isNull);
    expect(stats.budgetUsed(0), isNull);
  });
}
