import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../reports/presentation/reports_page.dart';
import '../../time_tracking/application/time_tracking_providers.dart';
import '../../work/application/work_providers.dart';
import '../application/timesheet_import_providers.dart';
import '../domain/timesheet_generator.dart';
import 'timesheet_styles.dart';
import '../../../core/theme/tempo_palette.dart';

/// What the dialog did: the generated file, and whether it was saved
/// locally as well.
class GenerateTimesheetResult {
  const GenerateTimesheetResult({required this.file, required this.saved});

  final GeneratedTimesheet file;
  final bool saved;
}

/// Generates the OpenValue timesheet for [month] (server-side, from the
/// private template), then offers it as a download. The file also stays in
/// the month's archive.
Future<GenerateTimesheetResult?> showGenerateTimesheetDialog(
  BuildContext context, {
  required DateTime month,
}) => showDialog<GenerateTimesheetResult>(
  context: context,
  barrierDismissible: false,
  builder: (_) => GenerateTimesheetDialog(month: month),
);

class GenerateTimesheetDialog extends ConsumerStatefulWidget {
  const GenerateTimesheetDialog({super.key, required this.month});

  final DateTime month;

  @override
  ConsumerState<GenerateTimesheetDialog> createState() =>
      _GenerateTimesheetDialogState();
}

class _GenerateTimesheetDialogState
    extends ConsumerState<GenerateTimesheetDialog> {
  String? _assignmentId;
  bool _busy = false;
  String? _error;

  /// The assignment with the most hours in the month, so the usual choice
  /// is preselected.
  String? _busiestAssignment() {
    final entries = ref.read(timeEntriesProvider).valueOrNull ?? const [];
    final totals = <String, Duration>{};
    for (final entry in entries) {
      if (entry.isRunning ||
          entry.startedAt.year != widget.month.year ||
          entry.startedAt.month != widget.month.month) {
        continue;
      }
      totals[entry.assignmentId] =
          (totals[entry.assignmentId] ?? Duration.zero) + entry.duration;
    }
    if (totals.isEmpty) return null;
    return (totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
        .first
        .key;
  }

  Future<void> _generate() async {
    final assignmentId = _assignmentId;
    if (assignmentId == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await ref
          .read(timesheetGeneratorProvider)
          .generate(month: widget.month, assignmentId: assignmentId);
      final bytes = await ref
          .read(timesheetArchiveProvider)
          .download(file.storagePath);
      final saved = await ref.read(reportFileSaverProvider)(
        file.fileName,
        bytes,
      );
      if (mounted) {
        Navigator.of(
          context,
        ).pop(GenerateTimesheetResult(file: file, saved: saved));
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final assignments = (ref.watch(assignmentsProvider).valueOrNull ?? [])
        .where((assignment) => !assignment.isArchived)
        .toList();
    final projects = {
      for (final project in ref.watch(projectsProvider).valueOrNull ?? [])
        project.id: project,
    };
    final clients = {
      for (final client in ref.watch(workClientsProvider).valueOrNull ?? [])
        client.id: client,
    };
    if (_assignmentId == null && assignments.isNotEmpty) {
      final busiest = _busiestAssignment();
      _assignmentId = assignments.any((a) => a.id == busiest)
          ? busiest
          : assignments.first.id;
    }

    String label(String id) {
      final assignment = assignments.firstWhere((a) => a.id == id);
      final project = projects[assignment.projectId];
      final client = clients[project?.clientId];
      final context = [?project?.name, ?client?.name].join(' · ');
      return context.isEmpty
          ? assignment.name
          : '${assignment.name} — $context';
    }

    return AlertDialog(
      title: const Text('Generate timesheet'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Fills the OpenValue "Urenverantwoording" for '
              '${DateFormat.yMMMM().format(widget.month)} with your hours on '
              'the assignment, plus sick leave, vacation and public holidays. '
              'The file is kept with this month\'s timesheet files.',
              style: TextStyle(fontSize: 12, color: tsMuted),
            ),
            const SizedBox(height: 16),
            if (assignments.isEmpty)
              Text(
                'Create an active assignment under Projects & assignments '
                'first.',
                style: TextStyle(fontSize: 12, color: tsInk),
              )
            else
              DropdownButtonFormField<String>(
                initialValue: _assignmentId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Assignment'),
                items: [
                  for (final assignment in assignments)
                    DropdownMenuItem(
                      value: assignment.id,
                      child: Text(
                        label(assignment.id),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _assignmentId = value),
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                'Could not generate the timesheet: $_error',
                style: TextStyle(
                  fontSize: 12,
                  color: themed(const Color(0xFFB42318)),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _busy || _assignmentId == null ? null : _generate,
          icon: _busy
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.description_outlined, size: 17),
          label: Text(_busy ? 'Generating…' : 'Generate'),
        ),
      ],
    );
  }
}
