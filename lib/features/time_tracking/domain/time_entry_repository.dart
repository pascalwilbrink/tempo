import 'time_entry.dart';

abstract interface class TimeEntryRepository {
  Stream<List<TimeEntry>> watchTimeEntries();

  Future<TimeEntry> startTimer({
    required String assignmentId,
    String? description,
    DateTime? startedAt,
  });

  Future<void> stopTimer(String id, {DateTime? endedAt});

  Future<TimeEntry> createTimeEntry({
    required String assignmentId,
    required DateTime startedAt,
    required DateTime endedAt,
    String? description,
    TimeEntryType type = TimeEntryType.worked,
  });

  Future<void> deleteTimeEntry(String id);
}
