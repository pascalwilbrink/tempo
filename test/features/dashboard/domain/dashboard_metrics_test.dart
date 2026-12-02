import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/dashboard/domain/dashboard_metrics.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';

var _n = 0;
TimeEntry _e(DateTime start, double hours, [String assignment = 'a1']) =>
    TimeEntry(
      id: 'e${_n++}',
      assignmentId: assignment,
      startedAt: start,
      endedAt: start.add(Duration(minutes: (hours * 60).round())),
      createdAt: start,
      updatedAt: start,
    );

void main() {
  test('finds the Monday of a week', () {
    expect(weekStart(DateTime(2026, 12, 2, 15)), DateTime(2026, 11, 30));
    expect(weekStart(DateTime(2026, 12, 6)), DateTime(2026, 11, 30));
    expect(weekStart(DateTime(2026, 11, 30)), DateTime(2026, 11, 30));
  });

  test('sums hours per day of the week', () {
    final days = hoursByDay([
      _e(DateTime(2026, 11, 30, 9), 8),
      _e(DateTime(2026, 12, 1, 9), 4),
      _e(DateTime(2026, 12, 1, 14), 3.5),
      _e(DateTime(2026, 12, 7, 9), 8), // next week
    ], DateTime(2026, 11, 30));

    expect(days, [8, 7.5, 0, 0, 0, 0, 0]);
  });

  test('compares month to date with the same days last month', () {
    final (current, previous) = monthToDate([
      _e(DateTime(2026, 3, 2, 9), 8),
      _e(DateTime(2026, 2, 27, 9), 6),
      _e(DateTime(2026, 2, 28, 9), 5),
      _e(DateTime(2026, 2, 3, 9), 7),
    ], DateTime(2026, 3, 31, 12));

    expect(current, 8);
    // February 2026 has 28 days, so all of it counts.
    expect(previous, 18);
  });

  test('groups hours and folds the smallest into one slice', () {
    final slices = distribution(
      [
        _e(DateTime(2026, 12, 1, 9), 5, 'a'),
        _e(DateTime(2026, 12, 1, 9), 3, 'b'),
        _e(DateTime(2026, 12, 1, 9), 2, 'c'),
        _e(DateTime(2026, 12, 1, 9), 1, 'd'),
        _e(DateTime(2026, 11, 1, 9), 9, 'e'), // outside the range
      ],
      keyOf: (e) => e.assignmentId,
      from: DateTime(2026, 12),
      until: DateTime(2027),
      maxSlices: 3,
    );

    expect(slices, [('a', 5.0), ('b', 3.0), (null, 3.0)]);
  });
}
