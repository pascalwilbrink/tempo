import '../../leave/domain/leave_day.dart';
import '../../time_tracking/domain/time_entry.dart';
import '../../time_tracking/domain/time_entry_repository.dart';
import 'imported_timesheet.dart';
import 'timesheet_file.dart';

/// What importing an [ImportedTimesheet] will create.
class TimesheetImportPlan {
  const TimesheetImportPlan({
    required this.entries,
    required this.skippedDates,
    required this.leaveHours,
    this.replaces,
    this.entriesToRemove = const [],
    this.leaveDatesToRemove = const [],
  });

  /// Builds a plan that logs each day's hours on [assignmentId].
  ///
  /// Every type with hours becomes one entry. Entries on the same day are
  /// placed back to back from [startMinute] (minutes after midnight), in
  /// [TimeEntryType] order.
  ///
  /// When [replacing] is the month's previous import, its entries and leave
  /// days are removed and this import takes their place. Entries added by
  /// hand are kept: days that have them are skipped when
  /// [skipDaysWithEntries] is set, so hours aren't logged twice.
  ///
  /// PTO days are booked as vacation, with the day's PTO hours, unless
  /// already booked (except days
  /// the replaced import booked, which are rebooked).
  factory TimesheetImportPlan.build({
    required ImportedTimesheet timesheet,
    required String assignmentId,
    required List<TimeEntry> existingEntries,
    int startMinute = 9 * 60,
    bool skipDaysWithEntries = true,
    TimesheetFile? replacing,
    List<LeaveDay> existingLeave = const [],
  }) {
    final replacedId = replacing?.id;
    final entriesToRemove = replacedId == null
        ? const <TimeEntry>[]
        : existingEntries.where((e) => e.importId == replacedId).toList();
    final leaveToRemove = replacedId == null
        ? const <DateTime>[]
        : [
            for (final day in existingLeave)
              if (day.importId == replacedId) day.date,
          ];
    final removedIds = {for (final e in entriesToRemove) e.id};
    final daysWithEntries = {
      for (final entry in existingEntries)
        if (!removedIds.contains(entry.id)) _dateOnly(entry.startedAt),
    };
    final bookedLeave = {
      for (final day in existingLeave)
        if (day.importId == null || day.importId != replacedId) day.date,
    };
    final entries = <NewTimeEntry>[];
    final skipped = <DateTime>[];
    final leave = <DateTime, double>{};

    for (final day in timesheet.days) {
      if (day.totalHours <= 0) continue;
      if (skipDaysWithEntries && daysWithEntries.contains(day.date)) {
        skipped.add(day.date);
        continue;
      }
      var cursor = day.date.add(Duration(minutes: startMinute));
      for (final type in TimeEntryType.values) {
        final hours = day.hours[type];
        if (hours == null || hours <= 0) continue;
        final end = cursor.add(Duration(minutes: (hours * 60).round()));
        entries.add(
          NewTimeEntry(
            assignmentId: assignmentId,
            startedAt: cursor,
            endedAt: end,
            description: day.description,
            type: type,
          ),
        );
        cursor = end;
      }
      final pto = day.hours[TimeEntryType.pto] ?? 0;
      if (pto > 0 && !bookedLeave.contains(day.date)) {
        leave[day.date] = pto;
      }
    }

    return TimesheetImportPlan(
      entries: entries,
      skippedDates: skipped,
      leaveHours: leave,
      replaces: replacing,
      entriesToRemove: entriesToRemove,
      leaveDatesToRemove: leaveToRemove,
    );
  }

  final List<NewTimeEntry> entries;

  /// Days left out because they already had time entries.
  final List<DateTime> skippedDates;

  /// Days with PTO ("Verlof") hours to book as vacation (not already
  /// booked), with those hours.
  final Map<DateTime, double> leaveHours;

  /// The days of [leaveHours], in date order.
  List<DateTime> get leaveDates => leaveHours.keys.toList()..sort();

  /// The month's previous import, which this one replaces.
  final TimesheetFile? replaces;

  /// The previous import's entries, removed by this import.
  final List<TimeEntry> entriesToRemove;

  /// The previous import's vacation days, removed by this import.
  final List<DateTime> leaveDatesToRemove;

  /// Removed entries that were edited after they were imported; replacing
  /// loses those edits.
  int get editedEntriesRemoved =>
      entriesToRemove.where((entry) => entry.wasEdited).length;

  double get totalHours => entries.fold(
    0,
    (sum, entry) =>
        sum + entry.endedAt.difference(entry.startedAt).inMinutes / 60,
  );

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);
}
