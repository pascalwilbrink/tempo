import '../../clients/domain/client.dart';
import '../../leave/domain/leave_day.dart';
import '../../settings/domain/user_settings.dart';
import '../../time_tracking/domain/time_entry.dart';
import '../../work/domain/assignment.dart';
import '../../work/domain/project.dart';

/// Entry types that count as work for billable time and breakdowns.
/// Leave-like types (PTO, sick leave, holidays, …) logged on an assignment
/// are left out there, but still count towards logged hours.
const workEntryTypes = {TimeEntryType.worked, TimeEntryType.overtime};

class MonthReport {
  const MonthReport({
    required this.month,
    required this.loggedHours,
    required this.leaveHours,
    required this.expectedHours,
    required this.expectedSoFarHours,
    required this.started,
  });

  /// First day of the month.
  final DateTime month;

  /// Hours from time entries.
  final double loggedHours;

  /// Booked leave hours not already logged as matching absence entries.
  final double leaveHours;

  /// Working days (minus public holidays) × hours per day.
  final double expectedHours;

  /// Expected hours up to and including today (the whole month once it
  /// has passed).
  final double expectedSoFarHours;

  /// Whether the month has begun.
  final bool started;

  double get totalHours => loggedHours + leaveHours;

  /// Hours compared with expected hours so far, or null for months that
  /// haven't started. Summed over the year this equals the overtime.
  double? get difference => started ? totalHours - expectedSoFarHours : null;
}

class ShareOfHours {
  const ShareOfHours({required this.label, required this.hours, this.detail});

  final String label;
  final String? detail;
  final double hours;
}

/// Everything the Reports page shows for one year.
class YearReport {
  const YearReport({
    required this.year,
    required this.months,
    required this.totalHours,
    required this.previousPeriodHours,
    required this.billableHours,
    required this.workHours,
    required this.daysWorked,
    required this.overtimeHours,
    required this.overtimeUntil,
    required this.byClient,
    required this.byAssignment,
  });

  /// Builds the report for [year] as of [today].
  ///
  /// - Totals and averages use time entries; booked leave counts its hours
  ///   towards monthly totals and overtime, so a week of vacation doesn't
  ///   show as missing hours. On a date with matching absence entries
  ///   (PTO for vacation, training for R&D, e.g. from an import) only the
  ///   hours beyond them count, so nothing is counted twice; a half day of
  ///   leave next to worked hours counts in full.
  /// - Overtime compares those hours with expected hours for working days up
  ///   to and including [today] (or the whole year for past years).
  /// - The previous-year comparison uses the same date range in the
  ///   previous year, so a year in progress is compared fairly.
  factory YearReport.compute({
    required int year,
    required DateTime today,
    required List<TimeEntry> entries,
    required List<Assignment> assignments,
    required List<Project> projects,
    required List<Client> clients,
    required List<LeaveDay> leaveDays,
    required Set<DateTime> holidays,
    required UserSettings settings,
    int maxBreakdownRows = 5,
  }) {
    final todayDate = DateTime(today.year, today.month, today.day);
    final yearStart = DateTime(year);
    final yearEnd = DateTime(year + 1);
    final periodEnd = todayDate.year == year
        ? DateTime(todayDate.year, todayDate.month, todayDate.day + 1)
        : yearEnd;

    double hoursOf(TimeEntry entry) =>
        entry.duration.inSeconds / Duration.secondsPerHour;
    DateTime dayOf(DateTime value) =>
        DateTime(value.year, value.month, value.day);

    final yearEntries = entries
        .where(
          (entry) =>
              !entry.startedAt.isBefore(yearStart) &&
              entry.startedAt.isBefore(yearEnd),
        )
        .toList();
    final entryDays = {for (final entry in yearEntries) dayOf(entry.startedAt)};
    // Absence hours already logged per date, by the leave type they cover.
    final loggedAbsence = <(DateTime, LeaveType), double>{};
    for (final entry in yearEntries) {
      final type = switch (entry.type) {
        TimeEntryType.pto => LeaveType.vacation,
        TimeEntryType.training => LeaveType.rnd,
        _ => null,
      };
      if (type == null) continue;
      final key = (dayOf(entry.startedAt), type);
      loggedAbsence[key] = (loggedAbsence[key] ?? 0) + hoursOf(entry);
    }
    // Leave hours per date beyond what is logged as matching absence.
    final uncoveredLeave = <DateTime, double>{};
    for (final day in leaveDays) {
      if (day.date.year != year ||
          holidays.contains(day.date) ||
          !settings.isWorkingDay(day.date)) {
        continue;
      }
      final hours = day.hours - (loggedAbsence[(day.date, day.type)] ?? 0);
      if (hours > 0) uncoveredLeave[day.date] = hours;
    }
    double leaveWhere(bool Function(DateTime date) test) => uncoveredLeave
        .entries
        .where((leave) => test(leave.key))
        .fold(0, (sum, leave) => sum + leave.value);

    bool expectedOn(DateTime day) =>
        settings.isWorkingDay(day) && !holidays.contains(day);
    double expectedBefore(DateTime from, DateTime until) {
      var hours = 0.0;
      for (
        var day = from;
        day.isBefore(until);
        day = DateTime(day.year, day.month, day.day + 1)
      ) {
        if (expectedOn(day)) hours += settings.hoursPerDay;
      }
      return hours;
    }

    final months = [
      for (var month = 1; month <= 12; month++)
        MonthReport(
          month: DateTime(year, month),
          loggedHours: yearEntries
              .where((entry) => entry.startedAt.month == month)
              .fold(0, (sum, entry) => sum + hoursOf(entry)),
          leaveHours: leaveWhere((date) => date.month == month),
          expectedHours: settings.expectedHoursInMonth(
            DateTime(year, month),
            holidays: holidays,
          ),
          expectedSoFarHours: expectedBefore(
            DateTime(year, month),
            DateTime(year, month + 1).isBefore(periodEnd)
                ? DateTime(year, month + 1)
                : periodEnd,
          ),
          started: DateTime(year, month).isBefore(periodEnd),
        ),
    ];

    final total = yearEntries.fold<double>(0, (s, e) => s + hoursOf(e));

    // Same date range, one year earlier.
    final previousStart = DateTime(year - 1);
    final previousEnd = DateTime(
      periodEnd.year - 1,
      periodEnd.month,
      periodEnd.day,
    );
    final previous = entries
        .where(
          (entry) =>
              !entry.startedAt.isBefore(previousStart) &&
              entry.startedAt.isBefore(previousEnd),
        )
        .fold<double>(0, (s, e) => s + hoursOf(e));

    // Overtime up to the end of the period.
    final periodEntryHours = yearEntries
        .where((entry) => entry.startedAt.isBefore(periodEnd))
        .fold<double>(0, (s, e) => s + hoursOf(e));
    final periodLeaveHours = leaveWhere((date) => date.isBefore(periodEnd));
    final expectedToDate = expectedBefore(yearStart, periodEnd);

    // Work hours (worked + overtime) by client and assignment.
    final assignmentById = {for (final a in assignments) a.id: a};
    final projectById = {for (final p in projects) p.id: p};
    final clientById = {for (final c in clients) c.id: c};
    final workEntries = yearEntries
        .where((entry) => workEntryTypes.contains(entry.type))
        .toList();
    final work = workEntries.fold<double>(0, (s, e) => s + hoursOf(e));
    final billable = workEntries
        .where(
          (entry) => assignmentById[entry.assignmentId]?.isBillable == true,
        )
        .fold<double>(0, (s, e) => s + hoursOf(e));

    final clientHours = <String, double>{};
    final assignmentHours = <String, double>{};
    for (final entry in workEntries) {
      final assignment = assignmentById[entry.assignmentId];
      final clientId = projectById[assignment?.projectId]?.clientId ?? '';
      clientHours[clientId] = (clientHours[clientId] ?? 0) + hoursOf(entry);
      assignmentHours[entry.assignmentId] =
          (assignmentHours[entry.assignmentId] ?? 0) + hoursOf(entry);
    }

    return YearReport(
      year: year,
      months: months,
      totalHours: total,
      previousPeriodHours: previous,
      billableHours: billable,
      workHours: work,
      daysWorked: entryDays.length,
      overtimeHours: periodEntryHours + periodLeaveHours - expectedToDate,
      overtimeUntil: periodEnd.subtract(const Duration(days: 1)),
      byClient: _topShares({
        for (final item in clientHours.entries)
          item.key: ShareOfHours(
            label: clientById[item.key]?.name ?? 'No client',
            hours: item.value,
          ),
      }, maxBreakdownRows),
      byAssignment: _topShares({
        for (final item in assignmentHours.entries)
          item.key: ShareOfHours(
            label: assignmentById[item.key]?.name ?? 'Deleted assignment',
            detail: projectById[assignmentById[item.key]?.projectId]?.name,
            hours: item.value,
          ),
      }, maxBreakdownRows),
    );
  }

  final int year;
  final List<MonthReport> months;

  /// Hours from time entries in the year.
  final double totalHours;

  /// Hours in the same date range of the previous year.
  final double previousPeriodHours;

  /// Work hours on billable assignments.
  final double billableHours;

  /// Worked + overtime hours (see [workEntryTypes]).
  final double workHours;

  /// Distinct days with at least one time entry.
  final int daysWorked;

  /// Logged hours (plus uncovered leave) minus expected hours, up to
  /// [overtimeUntil].
  final double overtimeHours;
  final DateTime overtimeUntil;

  /// Largest first; anything beyond the top rows is folded into "Other".
  final List<ShareOfHours> byClient;
  final List<ShareOfHours> byAssignment;

  /// Change against the previous period as a fraction (0.08 = +8%), or null
  /// when there is nothing to compare with.
  double? get changeFromPreviousPeriod => previousPeriodHours <= 0
      ? null
      : (totalHours - previousPeriodHours) / previousPeriodHours;

  /// Share of work hours that were billable, or null without work hours.
  double? get billableShare =>
      workHours <= 0 ? null : billableHours / workHours;

  double? get averageDay => daysWorked == 0 ? null : totalHours / daysWorked;

  static List<ShareOfHours> _topShares(
    Map<String, ShareOfHours> shares,
    int maxRows,
  ) {
    final sorted = shares.values.toList()
      ..sort((a, b) => b.hours.compareTo(a.hours));
    if (sorted.length <= maxRows) return sorted;
    final rest = sorted.skip(maxRows - 1);
    return [
      ...sorted.take(maxRows - 1),
      ShareOfHours(
        label: 'Other',
        detail: '${rest.length} more',
        hours: rest.fold(0, (sum, share) => sum + share.hours),
      ),
    ];
  }
}
