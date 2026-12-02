import '../../time_tracking/domain/time_entry_repository.dart';
import '../../work/domain/work_repository.dart';
import '../domain/default_hours.dart';
import '../domain/template_repository.dart';

/// Logs today's default template without any UI (the "Default hours"
/// notification action, possibly in a background isolate). Returns the
/// text to show in the notification afterwards.
class DefaultHoursService {
  const DefaultHoursService({
    required TemplateRepository templates,
    required WorkRepository work,
    required TimeEntryRepository timeEntries,
  }) : _templates = templates,
       _work = work,
       _timeEntries = timeEntries;

  final TemplateRepository _templates;
  final WorkRepository _work;
  final TimeEntryRepository _timeEntries;

  Future<String> logToday(DateTime now) async {
    final (defaults, templates, assignments, entries) = await (
      _templates.watchWeekdayDefaults().first,
      _templates.watchTemplates().first,
      _work.watchAssignments().first,
      _timeEntries.watchTimeEntries().first,
    ).wait;
    final decision = decideDefaultHours(
      now: now,
      weekdayDefaults: defaults,
      templates: templates,
      assignments: assignments,
      entries: entries,
    );
    switch (decision) {
      case CannotLogDefaultHours(:final message):
        return message;
      case LogDefaultHours(:final entry, :final assignment, :final hours):
        await _timeEntries.createTimeEntry(
          assignmentId: entry.assignmentId,
          startedAt: entry.startedAt,
          endedAt: entry.endedAt,
          description: entry.description,
          type: entry.type,
        );
        final text = hours % 1 == 0
            ? hours.toStringAsFixed(0)
            : hours.toStringAsFixed(1);
        return 'Logged ${text}h on ${assignment.name} for today.';
    }
  }
}
