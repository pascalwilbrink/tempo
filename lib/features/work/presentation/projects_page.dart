import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../clients/domain/client.dart';
import '../application/work_providers.dart';
import '../domain/project.dart';
import 'work_page_components.dart';
import '../../../core/theme/tempo_palette.dart';

class ProjectsPage extends ConsumerStatefulWidget {
  const ProjectsPage({super.key});
  @override
  ConsumerState<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends ConsumerState<ProjectsPage> {
  String _search = '';
  bool _showArchived = false;

  Future<void> _showProjectDialog({Project? project}) async {
    final clients =
        ref.read(workClientsProvider).valueOrNull ?? const <Client>[];
    if (clients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add a client before creating a project.'),
        ),
      );
      return;
    }
    final name = TextEditingController(text: project?.name ?? '');
    final description = TextEditingController(text: project?.description ?? '');
    var selectedClient = project?.clientId ?? clients.first.id;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(project == null ? 'Create project' : 'Edit project'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedClient,
                  decoration: const InputDecoration(labelText: 'Client'),
                  items: [
                    for (final client in clients)
                      DropdownMenuItem(
                        value: client.id,
                        child: Text(client.name),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedClient = value);
                    }
                  },
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Project name'),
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
              child: Text(project == null ? 'Create project' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
    if (result == true && name.text.trim().isNotEmpty) {
      try {
        final repository = ref.read(workRepositoryProvider);
        if (project == null) {
          await repository.createProject(
            clientId: selectedClient,
            name: name.text.trim(),
            description: description.text.trim(),
          );
        } else {
          await repository.updateProject(
            Project(
              id: project.id,
              clientId: selectedClient,
              name: name.text.trim(),
              description: description.text.trim().isEmpty
                  ? null
                  : description.text.trim(),
              isArchived: project.isArchived,
              createdAt: project.createdAt,
              updatedAt: DateTime.now(),
            ),
          );
        }
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not save project: $error')),
          );
        }
      }
    }
    name.dispose();
    description.dispose();
  }

  Future<void> _toggleArchived(Project project) async {
    try {
      await ref
          .read(workRepositoryProvider)
          .setProjectArchived(project.id, !project.isArchived);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update project: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final projectsAsync = ref.watch(projectsProvider);
    final clientsAsync = ref.watch(workClientsProvider);
    final projects = projectsAsync.valueOrNull ?? const <Project>[];
    final clients = clientsAsync.valueOrNull ?? const <Client>[];
    final clientNames = {for (final client in clients) client.id: client.name};
    final activeCount = projects.where((project) => !project.isArchived).length;
    final archivedCount = projects
        .where((project) => project.isArchived)
        .length;
    final clientCount = projects
        .where((project) => !project.isArchived)
        .map((project) => project.clientId)
        .toSet()
        .length;
    final filtered =
        projects.where((project) {
          if (project.isArchived != _showArchived) return false;
          final query = _search.trim().toLowerCase();
          return query.isEmpty ||
              project.name.toLowerCase().contains(query) ||
              (project.description ?? '').toLowerCase().contains(query) ||
              (clientNames[project.clientId] ?? '').toLowerCase().contains(
                query,
              );
        }).toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );

    return ColoredBox(
      color: themed(const Color(0xFFF7F8FC)),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(32, 30, 32, 40),
        children: [
          const WorkBreadcrumb(current: 'PROJECTS & ASSIGNMENTS'),
          const SizedBox(height: 18),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.go('/projects'),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Projects & assignments'),
            ),
          ),
          const SizedBox(height: 8),
          WorkPageHeader(
            title: 'Manage projects',
            subtitle: 'Projects group assignments under a client.',
            actionLabel: 'New project',
            icon: Icons.add,
            onAction: () => _showProjectDialog(),
          ),
          const SizedBox(height: 22),
          WorkStats(
            items: [
              WorkStat(
                label: 'Active projects',
                value: '$activeCount',
                icon: Icons.folder_open_outlined,
                tint: themed(const Color(0xFF6254E8)),
                background: themed(const Color(0xFFEFEDFF)),
              ),
              WorkStat(
                label: 'Archived projects',
                value: '$archivedCount',
                icon: Icons.archive_outlined,
                tint: themed(const Color(0xFF858A9B)),
                background: themed(const Color(0xFFF0F1F5)),
              ),
              WorkStat(
                label: 'Clients involved',
                value: '$clientCount',
                icon: Icons.business_outlined,
                tint: themed(const Color(0xFF438B78)),
                background: themed(const Color(0xFFEAF6F1)),
              ),
              WorkStat(
                label: 'Total projects',
                value: projects.length.toString(),
                icon: Icons.layers_outlined,
                tint: themed(const Color(0xFF5682D9)),
                background: themed(const Color(0xFFEAF1FF)),
              ),
            ],
          ),
          const SizedBox(height: 18),
          WorkListPanel(
            searchHint: 'Search projects or clients',
            search: _search,
            onSearchChanged: (value) => setState(() => _search = value),
            showArchived: _showArchived,
            onArchivedChanged: (value) => setState(() => _showArchived = value),
            resultCount: filtered.length,
            child: projectsAsync.when(
              loading: () => const WorkLoadingState(),
              error: (error, stack) => Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Unable to load projects: $error'),
              ),
              data: (_) => filtered.isEmpty
                  ? WorkEmptyState(
                      icon: Icons.folder_open_outlined,
                      title: _search.isNotEmpty
                          ? 'No matching projects'
                          : _showArchived
                          ? 'No archived projects'
                          : 'No projects yet',
                      message: _search.isNotEmpty
                          ? 'Try another search term or clear the search.'
                          : 'Create a project to group assignments for a client and keep your work organised.',
                      actionLabel: !_showArchived && _search.isEmpty
                          ? 'Create your first project'
                          : null,
                      onAction: !_showArchived && _search.isEmpty
                          ? () => _showProjectDialog()
                          : null,
                    )
                  : Column(
                      children: [
                        for (final project in filtered)
                          _ProjectListTile(
                            project: project,
                            clientName:
                                clientNames[project.clientId] ??
                                'Unknown client',
                            onEdit: () => _showProjectDialog(project: project),
                            onArchive: () => _toggleArchived(project),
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

class _ProjectListTile extends StatelessWidget {
  const _ProjectListTile({
    required this.project,
    required this.clientName,
    required this.onEdit,
    required this.onArchive,
  });
  final Project project;
  final String clientName;
  final VoidCallback onEdit;
  final VoidCallback onArchive;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14),
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(color: themed(const Color(0xFFEDEEF3))),
      ),
    ),
    child: Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: themed(const Color(0xFFEFEDFF)),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(
            Icons.folder_outlined,
            color: themed(const Color(0xFF6254E8)),
            size: 20,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                project.name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: themed(const Color(0xFF252733)),
                ),
              ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 7,
                runSpacing: 3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(
                    Icons.business_outlined,
                    size: 13,
                    color: themed(const Color(0xFF9297A7)),
                  ),
                  Text(
                    clientName,
                    style: TextStyle(
                      fontSize: 11,
                      color: themed(const Color(0xFF777D8E)),
                    ),
                  ),
                  if (project.description?.isNotEmpty == true) ...[
                    Text(
                      '·',
                      style: TextStyle(color: themed(const Color(0xFFB4B7C2))),
                    ),
                    Text(
                      project.description!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: themed(const Color(0xFF9297A7)),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        if (project.isArchived)
          Padding(
            padding: EdgeInsets.only(right: 8),
            child: _StatusPill(
              label: 'Archived',
              color: themed(const Color(0xFF858A9B)),
              background: themed(const Color(0xFFF0F1F5)),
            ),
          ),
        PopupMenuButton<String>(
          tooltip: 'Project actions',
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
                  project.isArchived
                      ? Icons.unarchive_outlined
                      : Icons.archive_outlined,
                ),
                title: Text(project.isArchived ? 'Restore' : 'Archive'),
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

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.color,
    required this.background,
  });
  final String label;
  final Color color;
  final Color background;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color),
    ),
  );
}
