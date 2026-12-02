import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/work_providers.dart';
import '../domain/assignment.dart';
import '../domain/project.dart';
import '../../../core/theme/tempo_palette.dart';

double? _parse(String text) => text.trim().isEmpty
    ? null
    : double.tryParse(text.trim().replaceAll(',', '.'));

/// Creates [assignment] when null, otherwise edits it. Returns true when
/// something was saved.
Future<bool> showAssignmentDialog(
  BuildContext context,
  WidgetRef ref, {
  Assignment? assignment,
}) async {
  final projects = (ref.read(projectsProvider).valueOrNull ?? const <Project>[])
      .where(
        (project) => !project.isArchived || project.id == assignment?.projectId,
      )
      .toList();
  final clientNames = <String, String>{
    for (final client in ref.read(workClientsProvider).valueOrNull ?? const [])
      client.id: client.name,
  };
  if (projects.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Create a project under “Manage projects” before adding an '
          'assignment.',
        ),
      ),
    );
    return false;
  }

  final result = await showDialog<Assignment>(
    context: context,
    builder: (_) => _AssignmentDialog(
      assignment: assignment,
      projects: projects,
      clientNames: clientNames,
    ),
  );
  if (result == null || !context.mounted) return false;
  try {
    final repository = ref.read(workRepositoryProvider);
    if (assignment == null) {
      await repository.createAssignment(
        projectId: result.projectId,
        name: result.name,
        description: result.description,
        isBillable: result.isBillable,
        hourlyRate: result.hourlyRate,
        budgetHours: result.budgetHours,
      );
    } else {
      await repository.updateAssignment(result);
    }
    return true;
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save assignment: $error')),
      );
    }
    return false;
  }
}

class _AssignmentDialog extends StatefulWidget {
  const _AssignmentDialog({
    required this.assignment,
    required this.projects,
    required this.clientNames,
  });

  final Assignment? assignment;
  final List<Project> projects;
  final Map<String, String> clientNames;

  @override
  State<_AssignmentDialog> createState() => _AssignmentDialogState();
}

class _AssignmentDialogState extends State<_AssignmentDialog> {
  late final _name = TextEditingController(text: widget.assignment?.name);
  late final _description = TextEditingController(
    text: widget.assignment?.description,
  );
  late final _rate = TextEditingController(
    text: widget.assignment?.hourlyRate?.toString() ?? '',
  );
  late final _budget = TextEditingController(
    text: _formatNumber(widget.assignment?.budgetHours),
  );
  late String _projectId =
      widget.projects.any((p) => p.id == widget.assignment?.projectId)
      ? widget.assignment!.projectId
      : widget.projects.first.id;
  late bool _billable = widget.assignment?.isBillable ?? true;
  String? _error;

  static String _formatNumber(double? value) => value == null
      ? ''
      : value == value.roundToDouble()
      ? value.toInt().toString()
      : '$value';

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _rate.dispose();
    _budget.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final rate = _parse(_rate.text);
    final budget = _parse(_budget.text);
    String? error;
    if (name.isEmpty) {
      error = 'Enter a name.';
    } else if (_billable &&
        _rate.text.trim().isNotEmpty &&
        (rate == null || rate < 0)) {
      error = 'Enter a valid hourly rate.';
    } else if (_budget.text.trim().isNotEmpty &&
        (budget == null || budget <= 0)) {
      error = 'Enter a budget above zero hours, or leave it empty.';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final now = DateTime.now();
    final description = _description.text.trim();
    Navigator.pop(
      context,
      Assignment(
        id: widget.assignment?.id ?? '',
        projectId: _projectId,
        name: name,
        description: description.isEmpty ? null : description,
        isBillable: _billable,
        hourlyRate: _billable ? rate : null,
        budgetHours: budget,
        isArchived: widget.assignment?.isArchived ?? false,
        createdAt: widget.assignment?.createdAt ?? now,
        updatedAt: now,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.assignment != null;
    return AlertDialog(
      title: Text(editing ? 'Edit assignment' : 'New assignment'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _projectId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Project'),
                items: [
                  for (final project in widget.projects)
                    DropdownMenuItem(
                      value: project.id,
                      child: Text(
                        widget.clientNames[project.clientId] == null
                            ? project.name
                            : '${project.name} · '
                                  '${widget.clientNames[project.clientId]}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _projectId = value);
                },
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _name,
                autofocus: !editing,
                decoration: const InputDecoration(labelText: 'Assignment name'),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _description,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _budget,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Budget (optional)',
                  suffixText: 'hours',
                  helperText: 'Shows progress on the assignment card',
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Billable'),
                subtitle: const Text(
                  'Time tracked against this assignment can be billed to the '
                  'client.',
                ),
                value: _billable,
                onChanged: (value) => setState(() => _billable = value),
              ),
              if (_billable)
                TextField(
                  controller: _rate,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Hourly rate (optional)',
                    prefixText: '€ ',
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: themed(const Color(0xFFCE5252))),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(editing ? 'Save changes' : 'Create assignment'),
        ),
      ],
    );
  }
}
