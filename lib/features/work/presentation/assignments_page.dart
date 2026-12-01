import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../clients/domain/client.dart';
import '../application/work_providers.dart';
import '../domain/assignment.dart';
import '../domain/project.dart';

class AssignmentsPage extends ConsumerStatefulWidget {
  const AssignmentsPage({super.key});
  @override
  ConsumerState<AssignmentsPage> createState() => _AssignmentsPageState();
}

class _AssignmentsPageState extends ConsumerState<AssignmentsPage> {
  String _search = '';
  bool _showArchived = false;

  Future<void> _showAssignmentDialog({Assignment? assignment}) async {
    final projects =
        (ref.read(projectsProvider).valueOrNull ?? const <Project>[])
            .where((p) => !p.isArchived || p.id == assignment?.projectId)
            .toList();
    if (projects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Create an active project before adding an assignment.',
          ),
        ),
      );
      return;
    }
    final name = TextEditingController(text: assignment?.name ?? '');
    final description = TextEditingController(
      text: assignment?.description ?? '',
    );
    final rate = TextEditingController(
      text: assignment?.hourlyRate?.toString() ?? '',
    );
    String selectedProject = projects.any((p) => p.id == assignment?.projectId)
        ? assignment!.projectId
        : projects.first.id;
    bool billable = assignment?.isBillable ?? true;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            assignment == null ? 'New assignment' : 'Edit assignment',
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: selectedProject,
                  decoration: const InputDecoration(labelText: 'Project'),
                  items: projects
                      .map(
                        (project) => DropdownMenuItem(
                          value: project.id,
                          child: Text(project.name),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null)
                      setDialogState(() => selectedProject = value);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Assignment name',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: description,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Billable'),
                  value: billable,
                  onChanged: (value) => setDialogState(() => billable = value),
                ),
                if (billable)
                  TextField(
                    controller: rate,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Hourly rate (optional)',
                      prefixText: '€ ',
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(
                assignment == null ? 'Create assignment' : 'Save changes',
              ),
            ),
          ],
        ),
      ),
    );
    if (result == true && name.text.trim().isNotEmpty) {
      try {
        final parsedRate = rate.text.trim().isEmpty
            ? null
            : double.tryParse(rate.text.replaceAll(',', '.'));
        if (billable &&
            rate.text.trim().isNotEmpty &&
            (parsedRate == null || parsedRate < 0)) {
          throw const FormatException(
            'Enter a valid non-negative hourly rate.',
          );
        }
        final repository = ref.read(workRepositoryProvider);
        if (assignment == null) {
          await repository.createAssignment(
            projectId: selectedProject,
            name: name.text,
            description: description.text,
            isBillable: billable,
            hourlyRate: billable ? parsedRate : null,
          );
        } else {
          await repository.updateAssignment(
            Assignment(
              id: assignment.id,
              projectId: selectedProject,
              name: name.text.trim(),
              description: description.text.trim().isEmpty
                  ? null
                  : description.text.trim(),
              isBillable: billable,
              hourlyRate: billable ? parsedRate : null,
              isArchived: assignment.isArchived,
              createdAt: assignment.createdAt,
              updatedAt: DateTime.now(),
            ),
          );
        }
      } catch (error) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not save assignment: $error')),
          );
      }
    }
    name.dispose();
    description.dispose();
    rate.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final assignments = ref.watch(assignmentsProvider);
    final projects = ref.watch(projectsProvider);
    final clients = ref.watch(workClientsProvider);
    final projectNames = <String, String>{
      for (final p in projects.valueOrNull ?? const <Project>[]) p.id: p.name,
    };
    final projectClients = <String, String>{
      for (final p in projects.valueOrNull ?? const <Project>[])
        p.id: p.clientId,
    };
    final clientNames = <String, String>{
      for (final c in clients.valueOrNull ?? const <Client>[]) c.id: c.name,
    };
    return ColoredBox(
      color: const Color(0xFFF7F8FC),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(32, 30, 32, 40),
        children: [
          const Text(
            'WORKSPACE  /  ASSIGNMENTS',
            style: TextStyle(
              fontSize: 9,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w700,
              color: Color(0xFFA0A4B1),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Assignments',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF20222D),
                      ),
                    ),
                    SizedBox(height: 7),
                    Text(
                      'Define the activities you track time against.',
                      style: TextStyle(fontSize: 13, color: Color(0xFF858A9B)),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: () => _showAssignmentDialog(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add assignment'),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              ChoiceChip(
                label: const Text('Projects'),
                selected: false,
                onSelected: (_) => context.go('/projects'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Assignments'),
                selected: true,
                onSelected: (_) => context.go('/assignments'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: const Color(0xFFE6E8EF)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 280,
                      child: TextField(
                        onChanged: (value) =>
                            setState(() => _search = value.toLowerCase()),
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: 'Search assignments',
                          prefixIcon: Icon(Icons.search, size: 19),
                        ),
                      ),
                    ),
                    const Spacer(),
                    FilterChip(
                      label: const Text('Show archived'),
                      selected: _showArchived,
                      onSelected: (value) =>
                          setState(() => _showArchived = value),
                    ),
                  ],
                ),
                const Divider(height: 26),
                assignments.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(),
                  ),
                  error: (error, stack) => Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('Unable to load assignments: $error'),
                  ),
                  data: (items) {
                    final filtered = items
                        .where(
                          (item) =>
                              item.isArchived == _showArchived &&
                              (item.name.toLowerCase().contains(_search) ||
                                  (item.description ?? '')
                                      .toLowerCase()
                                      .contains(_search) ||
                                  (projectNames[item.projectId] ?? '')
                                      .toLowerCase()
                                      .contains(_search) ||
                                  (clientNames[projectClients[item
                                              .projectId]] ??
                                          '')
                                      .toLowerCase()
                                      .contains(_search)),
                        )
                        .toList();
                    if (filtered.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 38),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.assignment_outlined,
                              size: 42,
                              color: Color(0xFFDCD9FB),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _showArchived
                                  ? 'No archived assignments'
                                  : 'No assignments yet',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Assignments belong to a project and are used for time tracking.',
                              style: TextStyle(
                                color: Color(0xFF858A9B),
                                fontSize: 12,
                              ),
                            ),
                            if (!_showArchived) ...[
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: () => _showAssignmentDialog(),
                                icon: const Icon(Icons.add),
                                label: const Text(
                                  'Create your first assignment',
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }
                    return Column(
                      children: [
                        for (final item in filtered)
                          _AssignmentRow(
                            assignment: item,
                            projectName:
                                projectNames[item.projectId] ??
                                'Unknown project',
                            clientName:
                                clientNames[projectClients[item.projectId]] ??
                                'Unknown client',
                            onEdit: () =>
                                _showAssignmentDialog(assignment: item),
                            onArchive: () => ref
                                .read(workRepositoryProvider)
                                .setAssignmentArchived(
                                  item.id,
                                  !item.isArchived,
                                ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AssignmentRow extends StatelessWidget {
  const _AssignmentRow({
    required this.assignment,
    required this.projectName,
    required this.clientName,
    required this.onEdit,
    required this.onArchive,
  });
  final Assignment assignment;
  final String projectName;
  final String clientName;
  final VoidCallback onEdit;
  final VoidCallback onArchive;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 76),
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Color(0xFFEDEEF3))),
    ),
    child: Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: const Color(0xFFEAF1FF),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.assignment_outlined,
            color: Color(0xFF5682D9),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                assignment.name,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF252733),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$clientName · $projectName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Color(0xFF9297A7)),
              ),
            ],
          ),
        ),
        Chip(
          label: Text(assignment.isBillable ? 'Billable' : 'Non-billable'),
          visualDensity: VisualDensity.compact,
        ),
        if (assignment.hourlyRate != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '€${assignment.hourlyRate!.toStringAsFixed(2)}/h',
              style: const TextStyle(fontSize: 11, color: Color(0xFF777D8E)),
            ),
          ),
        if (assignment.isArchived)
          const Chip(
            label: Text('Archived'),
            visualDensity: VisualDensity.compact,
          ),
        IconButton(
          tooltip: 'Edit assignment',
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined, size: 18),
        ),
        IconButton(
          tooltip: assignment.isArchived
              ? 'Restore assignment'
              : 'Archive assignment',
          onPressed: onArchive,
          icon: Icon(
            assignment.isArchived
                ? Icons.unarchive_outlined
                : Icons.archive_outlined,
            size: 18,
          ),
        ),
      ],
    ),
  );
}
