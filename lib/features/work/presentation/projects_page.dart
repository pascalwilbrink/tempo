import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../clients/domain/client.dart';
import '../application/work_providers.dart';
import '../domain/project.dart';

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
    String selectedClient = project?.clientId ?? clients.first.id;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(project == null ? 'New project' : 'Edit project'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: selectedClient,
                  decoration: const InputDecoration(labelText: 'Client'),
                  items: clients
                      .map(
                        (client) => DropdownMenuItem(
                          value: client.id,
                          child: Text(client.name),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null)
                      setDialogState(() => selectedClient = value);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Project name'),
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
            name: name.text,
            description: description.text,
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
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not save project: $error')),
          );
      }
    }
    name.dispose();
    description.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final projects = ref.watch(projectsProvider);
    final clients = ref.watch(workClientsProvider);
    final clientNames = <String, String>{
      for (final client in clients.valueOrNull ?? const <Client>[])
        client.id: client.name,
    };
    return ColoredBox(
      color: const Color(0xFFF7F8FC),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(32, 30, 32, 40),
        children: [
          const _Breadcrumb(),
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Projects',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF20222D),
                      ),
                    ),
                    SizedBox(height: 7),
                    Text(
                      'Organise client engagements and the work within them.',
                      style: TextStyle(fontSize: 13, color: Color(0xFF858A9B)),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: () => _showProjectDialog(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add project'),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const _WorkTabs(selected: 0),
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
                          hintText: 'Search projects',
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
                projects.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(),
                  ),
                  error: (error, stack) => Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('Unable to load projects: $error'),
                  ),
                  data: (items) {
                    final filtered = items
                        .where(
                          (project) =>
                              project.isArchived == _showArchived &&
                              (project.name.toLowerCase().contains(_search) ||
                                  (project.description ?? '')
                                      .toLowerCase()
                                      .contains(_search) ||
                                  (clientNames[project.clientId] ?? '')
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
                              Icons.folder_open_outlined,
                              size: 42,
                              color: Color(0xFFDCD9FB),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _showArchived
                                  ? 'No archived projects'
                                  : 'No projects yet',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Create a project to group assignments for a client.',
                              style: TextStyle(
                                color: Color(0xFF858A9B),
                                fontSize: 12,
                              ),
                            ),
                            if (!_showArchived) ...[
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: () => _showProjectDialog(),
                                icon: const Icon(Icons.add),
                                label: const Text('Create your first project'),
                              ),
                            ],
                          ],
                        ),
                      );
                    }
                    return Column(
                      children: [
                        for (final project in filtered)
                          _ProjectRow(
                            project: project,
                            clientName:
                                clientNames[project.clientId] ??
                                'Unknown client',
                            onEdit: () => _showProjectDialog(project: project),
                            onArchive: () => ref
                                .read(workRepositoryProvider)
                                .setProjectArchived(
                                  project.id,
                                  !project.isArchived,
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

class _ProjectRow extends StatelessWidget {
  const _ProjectRow({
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
            color: const Color(0xFFEFEDFF),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.folder_outlined, color: Color(0xFF6254E8)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                project.name,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF252733),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                clientName +
                    (project.description == null
                        ? ''
                        : ' · ' + project.description!),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Color(0xFF9297A7)),
              ),
            ],
          ),
        ),
        if (project.isArchived)
          const Chip(
            label: Text('Archived'),
            visualDensity: VisualDensity.compact,
          ),
        IconButton(
          tooltip: 'Edit project',
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined, size: 18),
        ),
        IconButton(
          tooltip: project.isArchived ? 'Restore project' : 'Archive project',
          onPressed: onArchive,
          icon: Icon(
            project.isArchived
                ? Icons.unarchive_outlined
                : Icons.archive_outlined,
            size: 18,
          ),
        ),
      ],
    ),
  );
}

class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb();
  @override
  Widget build(BuildContext context) => const Text(
    'WORKSPACE  /  PROJECTS',
    style: TextStyle(
      fontSize: 9,
      letterSpacing: 1.1,
      fontWeight: FontWeight.w700,
      color: Color(0xFFA0A4B1),
    ),
  );
}

class _WorkTabs extends StatelessWidget {
  const _WorkTabs({required this.selected});
  final int selected;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      ChoiceChip(
        label: const Text('Projects'),
        selected: selected == 0,
        onSelected: (_) => context.go('/projects'),
      ),
      const SizedBox(width: 8),
      ChoiceChip(
        label: const Text('Assignments'),
        selected: selected == 1,
        onSelected: (_) => context.go('/assignments'),
      ),
    ],
  );
}
