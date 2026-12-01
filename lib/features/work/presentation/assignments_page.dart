import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../clients/domain/client.dart';
import '../application/work_providers.dart';
import '../domain/assignment.dart';
import '../domain/project.dart';
import 'work_page_components.dart';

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
            .where(
              (project) =>
                  !project.isArchived || project.id == assignment?.projectId,
            )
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
    var selectedProject =
        projects.any((project) => project.id == assignment?.projectId)
        ? assignment!.projectId
        : projects.first.id;
    var billable = assignment?.isBillable ?? true;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            assignment == null ? 'Create assignment' : 'Edit assignment',
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedProject,
                  decoration: const InputDecoration(labelText: 'Project'),
                  items: [
                    for (final project in projects)
                      DropdownMenuItem(
                        value: project.id,
                        child: Text(project.name),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedProject = value);
                    }
                  },
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Assignment name',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: description,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Billable'),
                  subtitle: const Text(
                    'Time tracked against this assignment can be billed to the client.',
                  ),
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
            name: name.text.trim(),
            description: description.text.trim(),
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
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not save assignment: $error')),
          );
        }
      }
    }
    name.dispose();
    description.dispose();
    rate.dispose();
  }

  Future<void> _toggleArchived(Assignment assignment) async {
    try {
      await ref
          .read(workRepositoryProvider)
          .setAssignmentArchived(assignment.id, !assignment.isArchived);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update assignment: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final assignmentsAsync = ref.watch(assignmentsProvider);
    final projectsAsync = ref.watch(projectsProvider);
    final clientsAsync = ref.watch(workClientsProvider);
    final assignments = assignmentsAsync.valueOrNull ?? const <Assignment>[];
    final projects = projectsAsync.valueOrNull ?? const <Project>[];
    final clients = clientsAsync.valueOrNull ?? const <Client>[];
    final projectNames = {
      for (final project in projects) project.id: project.name,
    };
    final projectClients = {
      for (final project in projects) project.id: project.clientId,
    };
    final clientNames = {for (final client in clients) client.id: client.name};
    final activeCount = assignments.where((item) => !item.isArchived).length;
    final archivedCount = assignments.where((item) => item.isArchived).length;
    final billableCount = assignments
        .where((item) => !item.isArchived && item.isBillable)
        .length;
    final nonBillableCount = assignments
        .where((item) => !item.isArchived && !item.isBillable)
        .length;
    final filtered =
        assignments.where((item) {
          if (item.isArchived != _showArchived) return false;
          final query = _search.trim().toLowerCase();
          return query.isEmpty ||
              item.name.toLowerCase().contains(query) ||
              (item.description ?? '').toLowerCase().contains(query) ||
              (projectNames[item.projectId] ?? '').toLowerCase().contains(
                query,
              ) ||
              (clientNames[projectClients[item.projectId]] ?? '')
                  .toLowerCase()
                  .contains(query);
        }).toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );

    return ColoredBox(
      color: const Color(0xFFF7F8FC),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(32, 30, 32, 40),
        children: [
          const WorkBreadcrumb(current: 'PROJECTS & ASSIGNMENTS'),
          const SizedBox(height: 18),
          WorkPageHeader(
            title: 'Assignments',
            subtitle: 'Define the activities you track time against.',
            actionLabel: 'New assignment',
            icon: Icons.add,
            onAction: () => _showAssignmentDialog(),
          ),
          const SizedBox(height: 22),
          const WorkTabs(selected: 1),
          const SizedBox(height: 18),
          WorkStats(
            items: [
              WorkStat(
                label: 'Active assignments',
                value: '$activeCount',
                icon: Icons.assignment_outlined,
                tint: const Color(0xFF5682D9),
                background: const Color(0xFFEAF1FF),
              ),
              WorkStat(
                label: 'Billable',
                value: '$billableCount',
                icon: Icons.euro_symbol,
                tint: const Color(0xFF438B78),
                background: const Color(0xFFEAF6F1),
              ),
              WorkStat(
                label: 'Non-billable',
                value: '$nonBillableCount',
                icon: Icons.work_outline,
                tint: const Color(0xFFD58A3A),
                background: const Color(0xFFFFF3E5),
              ),
              WorkStat(
                label: 'Archived',
                value: '$archivedCount',
                icon: Icons.archive_outlined,
                tint: const Color(0xFF858A9B),
                background: const Color(0xFFF0F1F5),
              ),
            ],
          ),
          const SizedBox(height: 18),
          WorkListPanel(
            searchHint: 'Search assignments, projects or clients',
            search: _search,
            onSearchChanged: (value) => setState(() => _search = value),
            showArchived: _showArchived,
            onArchivedChanged: (value) => setState(() => _showArchived = value),
            resultCount: filtered.length,
            child: assignmentsAsync.when(
              loading: () => const WorkLoadingState(),
              error: (error, stack) => Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Unable to load assignments: $error'),
              ),
              data: (_) => filtered.isEmpty
                  ? WorkEmptyState(
                      icon: Icons.assignment_outlined,
                      title: _search.isNotEmpty
                          ? 'No matching assignments'
                          : _showArchived
                          ? 'No archived assignments'
                          : 'No assignments yet',
                      message: _search.isNotEmpty
                          ? 'Try another search term or clear the search.'
                          : 'Add assignments to your projects and use them to categorise tracked time.',
                      actionLabel: !_showArchived && _search.isEmpty
                          ? 'Create your first assignment'
                          : null,
                      onAction: !_showArchived && _search.isEmpty
                          ? () => _showAssignmentDialog()
                          : null,
                    )
                  : Column(
                      children: [
                        for (final item in filtered)
                          _AssignmentListTile(
                            assignment: item,
                            projectName:
                                projectNames[item.projectId] ??
                                'Unknown project',
                            clientName:
                                clientNames[projectClients[item.projectId]] ??
                                'Unknown client',
                            onEdit: () =>
                                _showAssignmentDialog(assignment: item),
                            onArchive: () => _toggleArchived(item),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AssignmentListTile extends StatelessWidget {
  const _AssignmentListTile({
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
    padding: const EdgeInsets.symmetric(vertical: 14),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Color(0xFFEDEEF3))),
    ),
    child: Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: const Color(0xFFEAF1FF),
            borderRadius: BorderRadius.circular(11),
          ),
          child: const Icon(
            Icons.assignment_outlined,
            color: Color(0xFF5682D9),
            size: 20,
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
              const SizedBox(height: 5),
              Wrap(
                spacing: 7,
                runSpacing: 3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    clientName,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF777D8E),
                    ),
                  ),
                  const Text('·', style: TextStyle(color: Color(0xFFB4B7C2))),
                  Text(
                    projectName,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF9297A7),
                    ),
                  ),
                  if (assignment.hourlyRate != null) ...[
                    const Text('·', style: TextStyle(color: Color(0xFFB4B7C2))),
                    Text(
                      '€${assignment.hourlyRate!.toStringAsFixed(2)}/h',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF777D8E),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        _AssignmentStatus(assignment: assignment),
        PopupMenuButton<String>(
          tooltip: 'Assignment actions',
          onSelected: (value) => value == 'edit' ? onEdit() : onArchive(),
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'edit',
              child: ListTile(
                leading: Icon(Icons.edit_outlined),
                title: Text('Edit'),
                contentPadding: EdgeInsets.zero,
                dense: true,
              ),
            ),
            PopupMenuItem(
              value: 'archive',
              child: ListTile(
                leading: Icon(
                  assignment.isArchived
                      ? Icons.unarchive_outlined
                      : Icons.archive_outlined,
                ),
                title: Text(assignment.isArchived ? 'Restore' : 'Archive'),
                contentPadding: EdgeInsets.zero,
                dense: true,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _AssignmentStatus extends StatelessWidget {
  const _AssignmentStatus({required this.assignment});
  final Assignment assignment;

  @override
  Widget build(BuildContext context) {
    final color = assignment.isArchived
        ? const Color(0xFF858A9B)
        : assignment.isBillable
        ? const Color(0xFF438B78)
        : const Color(0xFFD58A3A);
    final background = assignment.isArchived
        ? const Color(0xFFF0F1F5)
        : assignment.isBillable
        ? const Color(0xFFEAF6F1)
        : const Color(0xFFFFF3E5);
    final label = assignment.isArchived
        ? 'Archived'
        : assignment.isBillable
        ? 'Billable'
        : 'Non-billable';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
