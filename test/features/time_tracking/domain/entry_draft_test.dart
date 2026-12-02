import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/time_tracking/domain/entry_draft.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';

TimeEntry _e(DateTime start, Duration? length) => TimeEntry(
  id: '$start',
  assignmentId: 'a1',
  startedAt: start,
  endedAt: length == null ? null : start.add(length),
  createdAt: start,
  updatedAt: start,
);

void main() {
  final date = DateTime(2026, 12, 2);

  test('starts after the latest completed entry of the day', () {
    final minute = suggestedStartMinute(
      date: date,
      entries: [
        _e(DateTime(2026, 12, 2, 9), const Duration(hours: 3)),
        _e(DateTime(2026, 12, 2, 13), const Duration(hours: 2, minutes: 30)),
        _e(DateTime(2026, 12, 1, 9), const Duration(hours: 10)), // other day
        _e(DateTime(2026, 12, 2, 18), null), // running
      ],
    );

    expect(minute, 15 * 60 + 30);
  });

  test('falls back to the given start without entries', () {
    expect(
      suggestedStartMinute(date: date, entries: const [], fallbackMinute: 510),
      510,
    );
  });

  test('parses hours in several notations', () {
    expect(parseHours('7.5'), 7.5);
    expect(parseHours('7,5'), 7.5);
    expect(parseHours('7:45'), 7.75);
    expect(parseHours(' 8 '), 8);
    expect(parseHours('abc'), isNull);
    expect(parseHours('7:75'), isNull);
  });

  test('builds the entry window within the day', () {
    final window = entryWindow(date: date, startMinute: 9 * 60, hours: 7.5);

    expect(window!.start, DateTime(2026, 12, 2, 9));
    expect(window.end, DateTime(2026, 12, 2, 16, 30));
    expect(entryWindow(date: date, startMinute: 20 * 60, hours: 5), isNull);
    expect(entryWindow(date: date, startMinute: 9 * 60, hours: 0), isNull);
    expect(
      entryWindow(date: date, startMinute: 16 * 60, hours: 8)!.end,
      DateTime(2026, 12, 3),
    );
  });
}
