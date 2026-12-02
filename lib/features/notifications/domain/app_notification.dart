import 'package:intl/intl.dart';

import '../../budgets/domain/expense.dart';
import '../../budgets/domain/money.dart';
import '../../leave/domain/leave_allowance.dart';
import '../../leave/domain/leave_day.dart';
import '../../settings/domain/user_settings.dart';
import '../../time_tracking/domain/time_entry.dart';
import '../../work/domain/assignment.dart';
import '../../work/domain/assignment_stats.dart';

enum NotificationLevel { attention, info }

/// Something worth acting on, derived from the user's own data.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.detail,
    required this.route,
    this.level = NotificationLevel.attention,
  });

  /// Stable per condition, e.g. `missing-days-2026-12`.
  final String id;
  final String title;
  final String detail;

  /// Where to fix it.
  final String route;
  final NotificationLevel level;
}

/// A running timer this long is probably forgotten.
const forgottenTimerAfter = Duration(hours: 10);

/// Share of a budget at which a heads-up is shown.
const budgetWarningShare = 0.9;

/// Builds the notification list as of [now], most urgent first.
List<AppNotification> buildNotifications({
  required DateTime now,
  required List<TimeEntry> entries,
  required List<Assignment> assignments,
  required UserSettings settings,
  required Set<DateTime> holidays,
  required List<LeaveDay> leaveDays,
  required LeaveAllowance? allowance,
  required bool allowanceLoaded,
  bool? previousTimesheetGenerated,
  List<Expense> expenses = const [],
  bool expenseEmailSet = true,
}) {
  final today = DateTime(now.year, now.month, now.day);
  DateTime dayOf(DateTime value) =>
      DateTime(value.year, value.month, value.day);
  final loggedDays = {for (final entry in entries) dayOf(entry.startedAt)};
  final leaveDates = {for (final day in leaveDays) day.date};
  final notifications = <AppNotification>[];

  // 1. A timer that has been running for a long time.
  for (final entry in entries.where((e) => e.isRunning)) {
    final running = now.difference(entry.startedAt);
    if (running >= forgottenTimerAfter) {
      notifications.add(
        AppNotification(
          id: 'timer-${entry.id}',
          title: 'Timer running for ${running.inHours}h',
          detail:
              'Started ${DateFormat('EEE d MMM, HH:mm').format(entry.startedAt)}. '
              'Stop it, or fix the entry afterwards.',
          route: '/time-tracking',
        ),
      );
    }
  }

  // 2. Nothing logged today, past the reminder time.
  if (settings.shouldRemind(
    now: now,
    loggedToday: loggedDays.contains(today),
    isHoliday: holidays.contains(today),
  )) {
    notifications.add(
      const AppNotification(
        id: 'not-logged-today',
        title: 'No time logged today',
        detail: 'Register today’s hours before you forget.',
        route: '/time-tracking',
      ),
    );
  }

  // 3. Earlier workdays this month without entries or booked leave.
  final missing = settings
      .workingDaysInMonth(today, holidays: holidays)
      .where(
        (day) =>
            day.isBefore(today) &&
            !loggedDays.contains(day) &&
            !leaveDates.contains(day),
      )
      .toList();
  if (missing.isNotEmpty) {
    final shown = missing.take(4).map(DateFormat('EEE d').format).join(', ');
    notifications.add(
      AppNotification(
        id: 'missing-days-${DateFormat('yyyy-MM').format(today)}',
        title:
            '${missing.length} workday${missing.length == 1 ? '' : 's'} '
            'missing this month',
        detail: missing.length > 4 ? '$shown and more' : shown,
        route: '/timesheets',
      ),
    );
  }

  // 4. Last month had hours but no generated timesheet yet (unknown while
  // the month's files load).
  final previousMonth = DateTime(today.year, today.month - 1);
  if (previousTimesheetGenerated == false &&
      entries.any(
        (entry) =>
            entry.startedAt.year == previousMonth.year &&
            entry.startedAt.month == previousMonth.month,
      )) {
    final name = DateFormat.MMMM().format(previousMonth);
    notifications.add(
      AppNotification(
        id: 'timesheet-${DateFormat('yyyy-MM').format(previousMonth)}',
        title: 'Generate your $name timesheet',
        detail: '$name is over and its timesheet hasn’t been generated yet.',
        route:
            '/timesheets?month=${DateFormat('yyyy-MM').format(previousMonth)}',
      ),
    );
  }

  // 5. Expenses with a receipt that haven't been emailed yet.
  final unsent = expenses.where((e) => e.readyToSend).toList();
  if (unsent.isNotEmpty) {
    final total = unsent.fold<int>(0, (sum, e) => sum + e.amountCents);
    notifications.add(
      AppNotification(
        id: 'expenses-not-sent',
        title:
            '${unsent.length} expense${unsent.length == 1 ? '' : 's'} '
            'ready to send',
        detail: expenseEmailSet
            ? '${formatEuros(total, forceDecimals: true)} with receipts, '
                  'not emailed yet'
            : 'Add the address to send them to in Settings → Budgets',
        route: expenseEmailSet ? '/budgets' : '/settings',
        level: NotificationLevel.info,
      ),
    );
  }

  // 6. Assignments over or close to their budget.
  final stats = AssignmentStats.forEntries(entries, today: now);
  for (final assignment in assignments.where((a) => !a.isArchived)) {
    final budget = assignment.budgetHours;
    final used = stats[assignment.id]?.budgetUsed(budget);
    if (budget == null || used == null || used < budgetWarningShare) continue;
    final hours = NumberFormat.decimalPattern().format(
      stats[assignment.id]!.totalHours.round(),
    );
    final budgetText = NumberFormat.decimalPattern().format(budget.round());
    notifications.add(
      AppNotification(
        id: 'budget-${assignment.id}',
        title: used >= 1
            ? '${assignment.name} is over budget'
            : '${assignment.name} is at ${(used * 100).round()}% of budget',
        detail: '${hours}h of ${budgetText}h logged',
        route: '/projects',
        level: used >= 1 ? NotificationLevel.attention : NotificationLevel.info,
      ),
    );
  }

  // 7. No leave allowance for this year.
  if (allowanceLoaded && allowance == null) {
    notifications.add(
      AppNotification(
        id: 'allowance-${now.year}',
        title: 'Set up your ${now.year} leave allowance',
        detail: 'So Tempo can track your vacation balance.',
        route: '/leave',
        level: NotificationLevel.info,
      ),
    );
  }

  notifications.sort((a, b) => a.level.index.compareTo(b.level.index));
  return notifications;
}
