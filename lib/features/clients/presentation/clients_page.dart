import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../time_tracking/application/time_tracking_providers.dart';
import '../../time_tracking/domain/time_entry.dart';
import '../../work/application/work_providers.dart';
import '../../work/domain/assignment.dart';
import '../../work/domain/project.dart';
import '../application/client_providers.dart';
import '../domain/client.dart';
import '../domain/client_stats.dart';

const _ink = Color(0xFF292D3D);
const _muted = Color(0xFF858A9A);
const _subtle = Color(0xFFA0A4B1);
const _border = Color(0xFFE9EAF0);
const _danger = Color(0xFFCE5252);

/// Avatar tints (background, initials). Assigned by client id order, so a
/// client keeps its color when others are filtered out.
const _avatarTints = [
  (Color(0xFFF0EEFF), Color(0xFF5A4BE5)),
  (Color(0xFFEEF3FE), Color(0xFF4C6FD8)),
  (Color(0xFFEAF6EF), Color(0xFF2E8A5A)),
  (Color(0xFFFFF4E8), Color(0xFFC8742A)),
  (Color(0xFFFDEEF4), Color(0xFFC0507F)),
];

enum _Filter {
  active('Active clients'),
  archived('Archived clients'),
  all('All clients');

  const _Filter(this.label);

  final String label;
}

String _hours(double value) {
  final rounded = (value * 10).round() / 10;
  return '${NumberFormat.decimalPattern().format(rounded)}h';
}

String _assignments(int count) =>
    count == 0 ? 'No assignments' : '$count assignment${count == 1 ? '' : 's'}';

class ClientsPage extends ConsumerStatefulWidget {
  const ClientsPage({super.key});

  @override
  ConsumerState<ClientsPage> createState() => _ClientsPageState();
}

class _ClientsPageState extends ConsumerState<ClientsPage> {
  String _search = '';
  _Filter _filter = _Filter.active;

  Future<void> _addOrEdit([Client? client]) async {
    final result = await showDialog<Client>(
      context: context,
      builder: (_) => _ClientDialog(client: client),
    );
    if (result == null || !mounted) return;
    try {
      final repository = ref.read(clientRepositoryProvider);
      if (client == null) {
        await repository.create(
          name: result.name,
          notes: result.notes,
          email: result.email,
        );
      } else {
        await repository.update(result);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save client: $error')),
        );
      }
    }
  }

  Future<void> _setArchived(Client client, bool archived) async {
    final repository = ref.read(clientRepositoryProvider);
    await repository.setArchived(client.id, archived);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          archived
              ? '“${client.name}” archived.'
              : '“${client.name}” restored.',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repository.setArchived(client.id, !archived),
        ),
      ),
    );
  }

  Future<void> _delete(Client client) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete client?'),
        content: Text('“${client.name}” will be permanently deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: _danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(clientRepositoryProvider).delete(client.id);
    }
  }

  void _openDetails(Client client, ClientStats stats, Color tint, Color ink) {
    final projects = (ref.read(projectsProvider).valueOrNull ?? <Project>[])
        .where((p) => p.clientId == client.id)
        .toList();
    final assignments =
        (ref.read(assignmentsProvider).valueOrNull ?? <Assignment>[])
            .where((a) => projects.any((p) => p.id == a.projectId))
            .toList();
    final entries = ref.read(timeEntriesProvider).valueOrNull ?? <TimeEntry>[];
    showDialog<void>(
      context: context,
      builder: (_) => _ClientDetails(
        client: client,
        stats: stats,
        tint: tint,
        ink: ink,
        projects: projects,
        assignments: assignments,
        entries: entries,
        onEdit: () => _addOrEdit(client),
        onArchive: () => _setArchived(client, !client.isArchived),
        onDelete: stats.hasProjects ? null : () => _delete(client),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clientsAsync = ref.watch(clientsProvider);
    final clients = clientsAsync.valueOrNull ?? const <Client>[];
    final stats = ClientStats.forClients(
      projects: ref.watch(projectsProvider).valueOrNull ?? const [],
      assignments: ref.watch(assignmentsProvider).valueOrNull ?? const [],
      entries: ref.watch(timeEntriesProvider).valueOrNull ?? const [],
      today: DateTime.now(),
    );
    final sortedIds = clients.map((c) => c.id).toList()..sort();
    final query = _search.trim().toLowerCase();
    final visible = clients.where((client) {
      final matchesFilter = switch (_filter) {
        _Filter.active => !client.isArchived,
        _Filter.archived => client.isArchived,
        _Filter.all => true,
      };
      return matchesFilter &&
          (query.isEmpty ||
              client.name.toLowerCase().contains(query) ||
              (client.notes ?? '').toLowerCase().contains(query) ||
              (client.email ?? '').toLowerCase().contains(query));
    }).toList();

    return Container(
      color: const Color(0xFFF7F8FC),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Header(),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'One place for every client and engagement.',
                        style: TextStyle(fontSize: 12, color: _muted),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _addOrEdit,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add client'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: _border),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          SizedBox(
                            width: 260,
                            child: TextField(
                              onChanged: (value) =>
                                  setState(() => _search = value),
                              style: const TextStyle(fontSize: 12),
                              decoration: const InputDecoration(
                                isDense: true,
                                hintText: 'Search clients',
                                prefixIcon: Icon(Icons.search, size: 18),
                              ),
                            ),
                          ),
                          Container(
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              border: Border.all(color: _border),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<_Filter>(
                                value: _filter,
                                icon: const Icon(
                                  Icons.expand_more,
                                  size: 16,
                                  color: _muted,
                                ),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _ink,
                                ),
                                items: [
                                  for (final filter in _Filter.values)
                                    DropdownMenuItem(
                                      value: filter,
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.filter_alt_outlined,
                                            size: 15,
                                            color: _muted,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(filter.label),
                                        ],
                                      ),
                                    ),
                                ],
                                onChanged: (value) {
                                  if (value != null) {
                                    setState(() => _filter = value);
                                  }
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Divider(height: 1, color: _border),
                      if (clientsAsync.isLoading)
                        const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (clientsAsync.hasError)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Could not load clients: ${clientsAsync.error}',
                            style: const TextStyle(color: _muted),
                          ),
                        )
                      else if (visible.isEmpty)
                        _EmptyState(
                          searching: query.isNotEmpty,
                          filter: _filter,
                          onAdd: _addOrEdit,
                        )
                      else
                        for (final (index, client) in visible.indexed) ...[
                          if (index > 0)
                            const Divider(height: 1, color: _border),
                          Builder(
                            builder: (context) {
                              final (tint, ink) =
                                  _avatarTints[sortedIds.indexOf(client.id) %
                                      _avatarTints.length];
                              final clientStats =
                                  stats[client.id] ?? const ClientStats();
                              return _ClientRow(
                                client: client,
                                stats: clientStats,
                                tint: tint,
                                ink: ink,
                                onTap: () => _openDetails(
                                  client,
                                  clientStats,
                                  tint,
                                  ink,
                                ),
                              );
                            },
                          ),
                        ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'WORKSPACE  /  CLIENTS',
        style: TextStyle(
          fontSize: 10,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: _subtle,
        ),
      ),
      SizedBox(height: 14),
      Text(
        'Clients',
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.7,
          color: _ink,
        ),
      ),
      SizedBox(height: 6),
      Text(
        'Relationships, engagements, and time spent.',
        style: TextStyle(fontSize: 13, color: _muted),
      ),
    ],
  );
}

class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.name,
    required this.tint,
    required this.ink,
    this.size = 36,
  });

  final String name;
  final Color tint;
  final Color ink;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: tint,
      borderRadius: BorderRadius.circular(size / 4),
    ),
    child: Text(
      clientInitials(name),
      style: TextStyle(
        fontSize: size / 3.4,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
    ),
  );
}

class _ClientRow extends StatelessWidget {
  const _ClientRow({
    required this.client,
    required this.stats,
    required this.tint,
    required this.ink,
    required this.onTap,
  });

  final Client client;
  final ClientStats stats;
  final Color tint;
  final Color ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final identity = Row(
      children: [
        _Avatar(name: client.name, tint: tint, ink: ink),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      client.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ),
                  if (client.isArchived) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2F3F6),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'Archived',
                        style: TextStyle(fontSize: 9, color: _muted),
                      ),
                    ),
                  ],
                ],
              ),
              if (client.notes != null) ...[
                const SizedBox(height: 4),
                Text(
                  client.notes!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: _muted),
                ),
              ],
            ],
          ),
        ),
      ],
    );
    final assignments = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.work_outline, size: 15, color: _muted),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            _assignments(stats.activeAssignments),
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, color: _muted),
          ),
        ),
      ],
    );
    final hours = Text(
      _hours(stats.totalHours),
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: _ink,
      ),
    );

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 640) {
              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        identity,
                        const SizedBox(height: 10),
                        Padding(
                          padding: const EdgeInsets.only(left: 50),
                          child: Row(
                            children: [
                              Expanded(child: assignments),
                              hours,
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 18, color: _muted),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: identity),
                if (client.email != null) ...[
                  const SizedBox(width: 16),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 200),
                    child: Text(
                      client.email!,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, color: _muted),
                    ),
                  ),
                ],
                const SizedBox(width: 16),
                SizedBox(width: 110, child: assignments),
                SizedBox(
                  width: 72,
                  child: Align(alignment: Alignment.centerRight, child: hours),
                ),
                const SizedBox(width: 12),
                const Icon(Icons.chevron_right, size: 18, color: _muted),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.searching,
    required this.filter,
    required this.onAdd,
  });

  final bool searching;
  final _Filter filter;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: Column(
      children: [
        const Icon(Icons.people_outline, size: 34, color: _subtle),
        const SizedBox(height: 12),
        Text(
          searching
              ? 'No clients match your search'
              : filter == _Filter.archived
              ? 'No archived clients'
              : 'No clients yet',
          style: const TextStyle(fontWeight: FontWeight.w700, color: _ink),
        ),
        if (!searching && filter != _Filter.archived) ...[
          const SizedBox(height: 6),
          const Text(
            'Add a client, then create projects and assignments for them.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: _muted),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add client'),
          ),
        ],
      ],
    ),
  );
}

class _ClientDialog extends StatefulWidget {
  const _ClientDialog({this.client});

  final Client? client;

  @override
  State<_ClientDialog> createState() => _ClientDialogState();
}

class _ClientDialogState extends State<_ClientDialog> {
  late final _name = TextEditingController(text: widget.client?.name);
  late final _notes = TextEditingController(text: widget.client?.notes);
  late final _email = TextEditingController(text: widget.client?.email);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final email = _email.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a client name.');
      return;
    }
    if (email.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(
        () => _error = 'Enter a valid email address, or leave it empty.',
      );
      return;
    }
    final now = DateTime.now();
    final notes = _notes.text.trim();
    Navigator.pop(
      context,
      Client(
        id: widget.client?.id ?? '',
        name: name,
        notes: notes.isEmpty ? null : notes,
        email: email.isEmpty ? null : email,
        isArchived: widget.client?.isArchived ?? false,
        createdAt: widget.client?.createdAt ?? now,
        updatedAt: now,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.client == null ? 'Add client' : 'Edit client'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: widget.client == null,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Client name',
              hintText: 'e.g. Acme Inc.',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            decoration: const InputDecoration(
              labelText: 'Description (optional)',
              hintText: 'e.g. Product strategy & digital experiences',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
            decoration: const InputDecoration(
              labelText: 'Contact email (optional)',
            ),
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: _danger)),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _submit,
        child: Text(widget.client == null ? 'Add client' : 'Save changes'),
      ),
    ],
  );
}

class _ClientDetails extends StatelessWidget {
  const _ClientDetails({
    required this.client,
    required this.stats,
    required this.tint,
    required this.ink,
    required this.projects,
    required this.assignments,
    required this.entries,
    required this.onEdit,
    required this.onArchive,
    required this.onDelete,
  });

  final Client client;
  final ClientStats stats;
  final Color tint;
  final Color ink;
  final List<Project> projects;
  final List<Assignment> assignments;
  final List<TimeEntry> entries;
  final VoidCallback onEdit;
  final VoidCallback onArchive;

  /// Null when the client has projects (archive instead).
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final hoursByAssignment = <String, double>{};
    for (final entry in entries) {
      hoursByAssignment[entry.assignmentId] =
          (hoursByAssignment[entry.assignmentId] ?? 0) +
          entry.duration.inSeconds / Duration.secondsPerHour;
    }
    void close(VoidCallback action) {
      Navigator.pop(context);
      action();
    }

    return AlertDialog(
      title: Row(
        children: [
          _Avatar(name: client.name, tint: tint, ink: ink, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(client.name, style: const TextStyle(fontSize: 18)),
                if (client.notes != null)
                  Text(
                    client.notes!,
                    style: const TextStyle(fontSize: 12, color: _muted),
                  ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (client.email != null)
                Row(
                  children: [
                    const Icon(Icons.mail_outline, size: 16, color: _muted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SelectableText(
                        client.email!,
                        style: const TextStyle(fontSize: 12, color: _ink),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy email',
                      visualDensity: VisualDensity.compact,
                      onPressed: () =>
                          Clipboard.setData(ClipboardData(text: client.email!)),
                      icon: const Icon(Icons.copy, size: 15, color: _muted),
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _Figure(value: _hours(stats.totalHours), label: 'Total'),
                  _Figure(value: _hours(stats.monthHours), label: 'This month'),
                  _Figure(
                    value: stats.lastEntry == null
                        ? '—'
                        : DateFormat.yMMMd().format(stats.lastEntry!),
                    label: 'Last logged',
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Text(
                'PROJECTS & ASSIGNMENTS',
                style: TextStyle(
                  fontSize: 9,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                  color: _subtle,
                ),
              ),
              const SizedBox(height: 6),
              if (projects.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No projects yet. Add one under Projects & assignments '
                    '→ Manage projects.',
                    style: TextStyle(fontSize: 12, color: _muted),
                  ),
                ),
              for (final project in projects) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 4),
                  child: Text(
                    project.isArchived
                        ? '${project.name} (archived)'
                        : project.name,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ),
                for (final assignment in assignments.where(
                  (a) => a.projectId == project.id,
                ))
                  Padding(
                    padding: const EdgeInsets.only(left: 12, bottom: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            assignment.isArchived
                                ? '${assignment.name} (archived)'
                                : assignment.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: _muted),
                          ),
                        ),
                        Text(
                          _hours(hoursByAssignment[assignment.id] ?? 0),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _ink,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (onDelete != null)
          TextButton(
            onPressed: () => close(onDelete!),
            style: TextButton.styleFrom(foregroundColor: _danger),
            child: const Text('Delete'),
          ),
        TextButton(
          onPressed: () => close(onArchive),
          child: Text(client.isArchived ? 'Restore' : 'Archive'),
        ),
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            context.go('/projects');
          },
          child: const Text('Open projects'),
        ),
        FilledButton(onPressed: () => close(onEdit), child: const Text('Edit')),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 10, color: _subtle)),
      ],
    ),
  );
}
