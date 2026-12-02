import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../time_tracking/application/time_tracking_providers.dart';
import '../../time_tracking/domain/time_entry.dart';
import '../../work/application/work_providers.dart';
import '../../work/domain/assignment.dart';
import '../domain/template_application.dart';
import '../domain/time_entry_template.dart';
import '../../../core/theme/tempo_palette.dart';

/// Logs [template] for today. Asks for an assignment when the template has
/// none (or its assignment is archived), and confirms when time is already
/// logged today. Returns true when an entry was created.
Future<bool> applyTemplateToday(
  BuildContext context,
  WidgetRef ref,
  TimeEntryTemplate template,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final assignments =
      (ref.read(assignmentsProvider).valueOrNull ?? const <Assignment>[])
          .where((a) => !a.isArchived)
          .toList();
  if (assignments.isEmpty) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Create an assignment before logging time.'),
      ),
    );
    return false;
  }

  final String assignmentId;
  final saved = template.assignmentId;
  if (saved != null && assignments.any((a) => a.id == saved)) {
    assignmentId = saved;
  } else {
    final picked = await showDialog<String>(
      context: context,
      builder: (_) =>
          _PickAssignmentDialog(template: template, assignments: assignments),
    );
    if (picked == null || !context.mounted) return false;
    assignmentId = picked;
  }

  final now = DateTime.now();
  final today = (ref.read(timeEntriesProvider).valueOrNull ?? <TimeEntry>[])
      .where(
        (e) =>
            e.startedAt.year == now.year &&
            e.startedAt.month == now.month &&
            e.startedAt.day == now.day,
      )
      .toList();
  if (today.isNotEmpty) {
    final logged = today.fold<double>(
      0,
      (sum, e) => sum + e.duration.inMinutes / 60,
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Already logged today'),
        content: Text(
          'You have ${logged.toStringAsFixed(1)}h logged today. Add '
          '“${template.name}” as well?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Add anyway'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return false;
  }

  final draft = entryFromTemplate(
    template,
    date: now,
    assignmentId: assignmentId,
  );
  try {
    final repository = ref.read(timeEntryRepositoryProvider);
    final created = await repository.createTimeEntry(
      assignmentId: draft.assignmentId,
      startedAt: draft.startedAt,
      endedAt: draft.endedAt,
      description: draft.description,
      type: draft.type,
    );
    final hours = template.duration.inMinutes / 60;
    final name = assignments.firstWhere((a) => a.id == assignmentId).name;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Logged ${hours.toStringAsFixed(hours % 1 == 0 ? 0 : 1)}h on '
          '$name.',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repository.deleteTimeEntry(created.id),
        ),
      ),
    );
    return true;
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text('Could not log time: $error')),
    );
    return false;
  }
}

class _PickAssignmentDialog extends StatefulWidget {
  const _PickAssignmentDialog({
    required this.template,
    required this.assignments,
  });

  final TimeEntryTemplate template;
  final List<Assignment> assignments;

  @override
  State<_PickAssignmentDialog> createState() => _PickAssignmentDialogState();
}

class _PickAssignmentDialogState extends State<_PickAssignmentDialog> {
  late String _selected = widget.assignments.first.id;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Log “${widget.template.name}”'),
    content: SizedBox(
      width: 400,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'This template has no assignment yet. Edit the template to set '
            'one, so it applies in one click next time.',
            style: TextStyle(
              fontSize: 12,
              color: themed(const Color(0xFF858A9A)),
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _selected,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Assignment'),
            items: [
              for (final assignment in widget.assignments)
                DropdownMenuItem(
                  value: assignment.id,
                  child: Text(assignment.name),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _selected = value);
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _selected),
        child: const Text('Log time'),
      ),
    ],
  );
}
