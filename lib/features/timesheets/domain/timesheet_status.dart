import '../../leave/domain/leave_day.dart';
import '../../time_tracking/domain/time_entry.dart';
import 'timesheet_file.dart';

enum TimesheetState {
  /// No timesheet generated for the month yet.
  notGenerated,

  /// Generated, and nothing it covers changed since.
  upToDate,

  /// Hours or leave changed after it was generated.
  outOfDate,
}

/// Absence is taken from any assignment, like the `generateTimesheet`
/// function does (`functions/src/timesheet/days.ts`).
const _absenceTypes = {
  TimeEntryType.sickLeave,
  TimeEntryType.pto,
  TimeEntryType.publicHoliday,
};

/// Whether a month's generated timesheet still matches Tempo's data.
class TimesheetStatus {
  const TimesheetStatus._({
    required this.month,
    required this.state,
    required this.loggedHours,
    this.timesheet,
    this.changedEntries = 0,
    this.removedEntries = 0,
    this.changedLeaveDays = 0,
  });

  /// First day of the month.
  final DateTime month;
  final TimesheetState state;

  /// Hours logged in the month (finished entries, all assignments).
  final double loggedHours;

  /// The current generated timesheet, if any.
  final TimesheetFile? timesheet;

  /// Entries it would include that were added or edited after it was
  /// generated.
  final int changedEntries;

  /// Entries it included that are gone now (deleted, or moved out of the
  /// month or the assignment).
  final int removedEntries;

  /// Leave days in the month booked or changed after it was generated.
  final int changedLeaveDays;

  /// The status of [month] (any day in it), from that month's archived
  /// [files], all time [entries] and the year's [leaveDays].
  ///
  /// Changes are found by timestamp: entries and leave days are compared
  /// with the timesheet's creation time, and the entries it would contain
  /// now are counted against how many it used. A removed leave day isn't
  /// noticed.
  static TimesheetStatus compute({
    required DateTime month,
    required List<TimesheetFile> files,
    required List<TimeEntry> entries,
    required List<LeaveDay> leaveDays,
  }) {
    final first = DateTime(month.year, month.month);
    bool inMonth(DateTime date) =>
        date.year == first.year && date.month == first.month;
    final monthEntries = [
      for (final entry in entries)
        if (!entry.isRunning && inMonth(entry.startedAt)) entry,
    ];
    final logged = monthEntries.fold<double>(
      0,
      (sum, entry) => sum + entry.duration.inMinutes / 60,
    );

    final generated =
        files
            .where(
              (file) =>
                  file.kind == TimesheetFileKind.exported &&
                  file.status == TimesheetFileStatus.active,
            )
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (generated.isEmpty) {
      return TimesheetStatus._(
        month: first,
        state: TimesheetState.notGenerated,
        loggedHours: logged,
      );
    }

    final timesheet = generated.first;
    final since = timesheet.createdAt;
    final included = [
      for (final entry in monthEntries)
        if (entry.duration > Duration.zero &&
            (timesheet.assignmentId == null ||
                entry.assignmentId == timesheet.assignmentId ||
                _absenceTypes.contains(entry.type)))
          entry,
    ];
    final changed = included.where((e) => e.updatedAt.isAfter(since)).length;
    // Entries that existed when it was generated; fewer than it used means
    // some were removed since.
    final existedThen = included.where((e) => !e.createdAt.isAfter(since));
    final removed = timesheet.entryCount > existedThen.length
        ? timesheet.entryCount - existedThen.length
        : 0;
    final changedLeave = leaveDays
        .where((day) => inMonth(day.date) && day.updatedAt.isAfter(since))
        .length;

    return TimesheetStatus._(
      month: first,
      state: changed + removed + changedLeave == 0
          ? TimesheetState.upToDate
          : TimesheetState.outOfDate,
      loggedHours: logged,
      timesheet: timesheet,
      changedEntries: changed,
      removedEntries: removed,
      changedLeaveDays: changedLeave,
    );
  }
}
