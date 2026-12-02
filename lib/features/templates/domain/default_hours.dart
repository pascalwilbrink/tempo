import '../../time_tracking/domain/time_entry.dart';
import '../../time_tracking/domain/time_entry_repository.dart';
import '../../work/domain/assignment.dart';
import 'template_application.dart';
import 'time_entry_template.dart';

/// What "Default hours" (a reminder's action button) does today: log the
/// weekday's default template, or say why it can't without asking anything.
sealed class DefaultHoursDecision {
  const DefaultHoursDecision();
}

/// Log [entry] (from [template] on [assignment]).
class LogDefaultHours extends DefaultHoursDecision {
  const LogDefaultHours({
    required this.template,
    required this.assignment,
    required this.entry,
  });

  final TimeEntryTemplate template;
  final Assignment assignment;
  final NewTimeEntry entry;

  double get hours => template.duration.inMinutes / 60;
}

/// Nothing is logged; [message] says why (shown in the notification).
class CannotLogDefaultHours extends DefaultHoursDecision {
  const CannotLogDefaultHours(this.message);

  final String message;
}

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Decides "Default hours" for [now]. Unlike applying a template in the
/// app, nothing can be asked here, so it only logs when the weekday has a
/// default template with an active assignment and nothing is logged today.
DefaultHoursDecision decideDefaultHours({
  required DateTime now,
  required Map<int, String> weekdayDefaults,
  required List<TimeEntryTemplate> templates,
  required List<Assignment> assignments,
  required List<TimeEntry> entries,
}) {
  final weekday = _weekdays[now.weekday - 1];
  final templateId = weekdayDefaults[now.weekday];
  final template = templates.where((t) => t.id == templateId).firstOrNull;
  if (template == null) {
    return CannotLogDefaultHours(
      'No default template for $weekday. Set one in Templates.',
    );
  }
  final assignment = assignments
      .where((a) => a.id == template.assignmentId && !a.isArchived)
      .firstOrNull;
  if (assignment == null) {
    return CannotLogDefaultHours(
      '“${template.name}” has no active assignment. Open Tempo to log it.',
    );
  }
  final loggedToday = entries.any(
    (e) =>
        e.startedAt.year == now.year &&
        e.startedAt.month == now.month &&
        e.startedAt.day == now.day,
  );
  if (loggedToday) {
    return const CannotLogDefaultHours('Time is already logged today.');
  }
  return LogDefaultHours(
    template: template,
    assignment: assignment,
    entry: entryFromTemplate(template, date: now, assignmentId: assignment.id),
  );
}
