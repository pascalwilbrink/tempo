import '../../time_tracking/domain/time_entry.dart';

/// Logged hours on one assignment.
class AssignmentStats {
  const AssignmentStats({
    this.totalHours = 0,
    this.monthHours = 0,
    this.firstEntry,
    this.lastEntry,
  });

  final double totalHours;

  /// Hours in the current calendar month.
  final double monthHours;
  final DateTime? firstEntry;
  final DateTime? lastEntry;

  /// Share of [budgetHours] used, or null without a budget.
  double? budgetUsed(double? budgetHours) =>
      budgetHours == null || budgetHours <= 0 ? null : totalHours / budgetHours;

  /// Stats per assignment id, as of [today].
  static Map<String, AssignmentStats> forEntries(
    List<TimeEntry> entries, {
    required DateTime today,
  }) {
    final totals = <String, double>{};
    final month = <String, double>{};
    final first = <String, DateTime>{};
    final last = <String, DateTime>{};
    for (final entry in entries) {
      final id = entry.assignmentId;
      final hours = entry.duration.inSeconds / Duration.secondsPerHour;
      totals[id] = (totals[id] ?? 0) + hours;
      if (entry.startedAt.year == today.year &&
          entry.startedAt.month == today.month) {
        month[id] = (month[id] ?? 0) + hours;
      }
      if (first[id] == null || entry.startedAt.isBefore(first[id]!)) {
        first[id] = entry.startedAt;
      }
      if (last[id] == null || entry.startedAt.isAfter(last[id]!)) {
        last[id] = entry.startedAt;
      }
    }
    return {
      for (final id in totals.keys)
        id: AssignmentStats(
          totalHours: totals[id]!,
          monthHours: month[id] ?? 0,
          firstEntry: first[id],
          lastEntry: last[id],
        ),
    };
  }
}
