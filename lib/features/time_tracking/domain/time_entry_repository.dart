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

  /// Saves changes to a completed entry (assignment, times, description,
  /// type). Running entries are stopped with [stopTimer] instead.
  Future<void> updateTimeEntry(TimeEntry entry);

  /// Creates several completed entries in one atomic write.
  Future<void> createTimeEntries(List<NewTimeEntry> entries);

  Future<void> deleteTimeEntry(String id);
}

/// A completed time entry that has not been stored yet.
class NewTimeEntry {
  const NewTimeEntry({
    required this.assignmentId,
    required this.startedAt,
    required this.endedAt,
    this.description,
    this.type = TimeEntryType.worked,
  });

  final String assignmentId;
  final DateTime startedAt;
  final DateTime endedAt;
  final String? description;
  final TimeEntryType type;
}
