import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/chart_colors.dart';
import '../../clients/domain/client.dart';
import '../../time_tracking/application/time_tracking_providers.dart';
import '../../time_tracking/domain/time_entry.dart';
import '../application/work_providers.dart';
import '../domain/assignment.dart';
import '../domain/assignment_stats.dart';
import '../domain/project.dart';
import 'assignment_dialog.dart';
import '../../../core/theme/tempo_palette.dart';

Color get _ink => themed(const Color(0xFF292D3D));
Color get _muted => themed(const Color(0xFF858A9A));
Color get _subtle => themed(const Color(0xFFA0A4B1));
Color get _purple => themed(const Color(0xFF5A4BE5));
Color get _border => themed(const Color(0xFFE9EAF0));
Color get _danger => themed(const Color(0xFFCE5252));

String _hours(double value) {
  final rounded = (value * 10).round() / 10;
  return '${NumberFormat.decimalPattern().format(rounded)}h';
}

/// Assignment cards: the work behind every logged hour.
class WorkOverviewPage extends ConsumerStatefulWidget {
  const WorkOverviewPage({super.key});

  @override
  ConsumerState<WorkOverviewPage> createState() => _WorkOverviewPageState();
}

class _WorkOverviewPageState extends ConsumerState<WorkOverviewPage> {
  bool _showArchived = false;

  Future<void> _setArchived(Assignment assignment, bool archived) async {
    await ref
        .read(workRepositoryProvider)
        .setAssignmentArchived(assignment.id, archived);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          archived
              ? '“${assignment.name}” archived.'
              : '“${assignment.name}” restored.',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => ref
              .read(workRepositoryProvider)
              .setAssignmentArchived(assignment.id, !archived),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final assignmentsAsync = ref.watch(assignmentsProvider);
    final projects =
        ref.watch(projectsProvider).valueOrNull ?? const <Project>[];
    final clients =
        ref.watch(workClientsProvider).valueOrNull ?? const <Client>[];
    final entries =
        ref.watch(timeEntriesProvider).valueOrNull ?? const <TimeEntry>[];
    final assignments = assignmentsAsync.valueOrNull ?? const <Assignment>[];
    final now = DateTime.now();
    final stats = AssignmentStats.forEntries(entries, today: now);
    final projectById = {for (final p in projects) p.id: p};
    final clientById = {for (final c in clients) c.id: c};
    final clientIds = clients.map((c) => c.id);

    final archivedCount = assignments.where((a) => a.isArchived).length;
    final visible =
        assignments.where((a) => a.isArchived == _showArchived).toList()
          ..sort((a, b) {
            final byHours = (stats[b.id]?.totalHours ?? 0).compareTo(
              stats[a.id]?.totalHours ?? 0,
            );
            return byHours != 0 ? byHours : a.name.compareTo(b.name);
          });

    return Container(
      color: themed(const Color(0xFFF7F8FC)),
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
                _Toolbar(
                  showArchived: _showArchived,
                  archivedCount: archivedCount,
                  activeCount: assignments.length - archivedCount,
                  onShowArchived: (value) =>
                      setState(() => _showArchived = value),
                  onNew: () => showAssignmentDialog(context, ref),
                ),
                const SizedBox(height: 16),
                if (assignmentsAsync.isLoading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (assignmentsAsync.hasError)
                  Text(
                    'Could not load assignments: ${assignmentsAsync.error}',
                    style: TextStyle(color: _muted),
                  )
                else if (visible.isEmpty)
                  _EmptyState(
                    archived: _showArchived,
                    onNew: () => showAssignmentDialog(context, ref),
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 1000
                          ? 4
                          : constraints.maxWidth >= 720
                          ? 3
                          : constraints.maxWidth >= 480
                          ? 2
                          : 1;
                      const gap = 16.0;
                      final width =
                          (constraints.maxWidth - gap * (columns - 1)) /
                          columns;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final assignment in visible)
                            SizedBox(
                              width: width,
                              child: _AssignmentCard(
                                assignment: assignment,
                                project: projectById[assignment.projectId],
                                client:
                                    clientById[projectById[assignment.projectId]
                                        ?.clientId],
                                clientColor: ChartColors.forEntity(
                                  projectById[assignment.projectId]?.clientId ??
                                      '',
                                  clientIds,
                                ),
                                stats:
                                    stats[assignment.id] ??
                                    const AssignmentStats(),
                                onEdit: () => showAssignmentDialog(
                                  context,
                                  ref,
                                  assignment: assignment,
                                ),
                                onArchive: () => _setArchived(
                                  assignment,
                                  !assignment.isArchived,
                                ),
                                onView: () => showDialog<void>(
                                  context: context,
                                  builder: (_) => _AssignmentDetails(
                                    assignment: assignment,
                                    project: projectById[assignment.projectId],
                                    client:
                                        clientById[projectById[assignment
                                                .projectId]
                                            ?.clientId],
                                    stats:
                                        stats[assignment.id] ??
                                        const AssignmentStats(),
                                    entries: entries
                                        .where(
                                          (e) =>
                                              e.assignmentId == assignment.id,
                                        )
                                        .toList(),
                                    onEdit: () => showAssignmentDialog(
                                      context,
                                      ref,
                                      assignment: assignment,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'WORKSPACE  /  PROJECTS & ASSIGNMENTS',
        style: TextStyle(
          fontSize: 10,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: _subtle,
        ),
      ),
      SizedBox(height: 14),
      Text(
        'Projects & assignments',
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.7,
          color: _ink,
        ),
      ),
      SizedBox(height: 6),
      Text(
        'The work behind every logged hour.',
        style: TextStyle(fontSize: 13, color: _muted),
      ),
    ],
  );
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.showArchived,
    required this.archivedCount,
    required this.activeCount,
    required this.onShowArchived,
    required this.onNew,
  });

  final bool showArchived;
  final int archivedCount;
  final int activeCount;
  final ValueChanged<bool> onShowArchived;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    final filters = Wrap(
      spacing: 6,
      children: [
        ChoiceChip(
          label: Text('Active · $activeCount'),
          selected: !showArchived,
          onSelected: (_) => onShowArchived(false),
          showCheckmark: false,
        ),
        ChoiceChip(
          label: Text('Archived · $archivedCount'),
          selected: showArchived,
          onSelected: (_) => onShowArchived(true),
          showCheckmark: false,
        ),
      ],
    );
    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: () => context.go('/projects/manage'),
          style: OutlinedButton.styleFrom(
            foregroundColor: _ink,
            backgroundColor: themed(Colors.white),
            side: BorderSide(color: _border),
          ),
          icon: const Icon(Icons.folder_open_outlined, size: 17),
          label: const Text('Manage projects'),
        ),
        FilledButton.icon(
          onPressed: onNew,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('New assignment'),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 640) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [actions, const SizedBox(height: 12), filters],
          );
        }
        return Row(
          children: [
            Expanded(child: filters),
            actions,
          ],
        );
      },
    );
  }
}

class _AssignmentCard extends StatelessWidget {
  const _AssignmentCard({
    required this.assignment,
    required this.project,
    required this.client,
    required this.clientColor,
    required this.stats,
    required this.onEdit,
    required this.onArchive,
    required this.onView,
  });

  final Assignment assignment;
  final Project? project;
  final Client? client;
  final Color clientColor;
  final AssignmentStats stats;
  final VoidCallback onEdit;
  final VoidCallback onArchive;
  final VoidCallback onView;

  String get _period {
    final first = stats.firstEntry;
    final last = stats.lastEntry;
    if (first == null || last == null) return 'No time logged yet';
    final month = DateFormat('MMM');
    final monthYear = DateFormat('MMM yyyy');
    if (first.year == last.year && first.month == last.month) {
      return monthYear.format(first);
    }
    return first.year == last.year
        ? '${month.format(first)} – ${monthYear.format(last)}'
        : '${monthYear.format(first)} – ${monthYear.format(last)}';
  }

  @override
  Widget build(BuildContext context) {
    final used = stats.budgetUsed(assignment.budgetHours);
    final over = used != null && used > 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
      decoration: BoxDecoration(
        color: themed(Colors.white),
        border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: clientColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  client?.name ?? 'No client',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: _muted),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                icon: Icon(Icons.more_horiz, size: 18, color: _muted),
                onSelected: (value) => switch (value) {
                  'edit' => onEdit(),
                  'archive' => onArchive(),
                  _ => onView(),
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'view', child: Text('View')),
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(
                    value: 'archive',
                    child: Text(assignment.isArchived ? 'Restore' : 'Archive'),
                  ),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 4),
                Text(
                  assignment.name,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  [
                    ?project?.name,
                    if (assignment.isArchived) 'Archived' else _period,
                  ].join(' · '),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: _muted),
                ),
                const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _Figure(
                        value: _hours(stats.totalHours),
                        label: 'Total hours',
                      ),
                    ),
                    _Figure(
                      value: '${_hours(stats.monthHours)} this month',
                      label: 'Monthly activity',
                      alignEnd: true,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Divider(height: 1, color: _border),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        used == null
                            ? 'No budget set'
                            : over
                            ? 'Over budget · ${_hours(assignment.budgetHours!)}'
                            : '${(used * 100).round()}% of '
                                  '${_hours(assignment.budgetHours!)} budget',
                        style: TextStyle(
                          fontSize: 10,
                          color: over ? _danger : _muted,
                          fontWeight: over ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (used != null)
                      Text(
                        '${(used * 100).round()}%',
                        style: TextStyle(
                          fontSize: 10,
                          color: over ? _danger : _muted,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: used == null ? 0 : used.clamp(0, 1).toDouble(),
                    minHeight: 5,
                    backgroundColor: themed(const Color(0xFFF0EEFD)),
                    color: over ? _danger : _purple,
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: onView,
                    style: TextButton.styleFrom(
                      foregroundColor: _purple,
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'View assignment',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(width: 2),
                        Icon(Icons.chevron_right, size: 16),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({
    required this.value,
    required this.label,
    this.alignEnd = false,
  });

  final String value;
  final String label;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: alignEnd
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start,
    children: [
      Text(
        value,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: _ink,
        ),
      ),
      const SizedBox(height: 4),
      Text(label, style: TextStyle(fontSize: 10, color: _subtle)),
    ],
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.archived, required this.onNew});

  final bool archived;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
    decoration: BoxDecoration(
      color: themed(Colors.white),
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      children: [
        Icon(Icons.work_outline, size: 34, color: _subtle),
        const SizedBox(height: 12),
        Text(
          archived ? 'No archived assignments' : 'No active assignments',
          style: TextStyle(fontWeight: FontWeight.w700, color: _ink),
        ),
        const SizedBox(height: 6),
        Text(
          archived
              ? 'Assignments you archive show up here.'
              : 'Create an assignment to start tracking time against it.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: _muted),
        ),
        if (!archived) ...[
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onNew,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('New assignment'),
          ),
        ],
      ],
    ),
  );
}

class _AssignmentDetails extends StatelessWidget {
  const _AssignmentDetails({
    required this.assignment,
    required this.project,
    required this.client,
    required this.stats,
    required this.entries,
    required this.onEdit,
  });

  final Assignment assignment;
  final Project? project;
  final Client? client;
  final AssignmentStats stats;
  final List<TimeEntry> entries;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final recent = [...entries]
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final rows = <(String, String)>[
      ('Project', project?.name ?? '—'),
      ('Client', client?.name ?? '—'),
      (
        'Billing',
        assignment.isBillable
            ? (assignment.hourlyRate == null
                  ? 'Billable'
                  : 'Billable · ${NumberFormat.simpleCurrency(name: 'EUR').format(assignment.hourlyRate)}/h')
            : 'Non-billable',
      ),
      (
        'Budget',
        assignment.budgetHours == null
            ? 'None'
            : '${_hours(stats.totalHours)} of ${_hours(assignment.budgetHours!)}',
      ),
      ('Total hours', _hours(stats.totalHours)),
      ('This month', _hours(stats.monthHours)),
      (
        'Last logged',
        stats.lastEntry == null
            ? '—'
            : DateFormat.yMMMd().format(stats.lastEntry!),
      ),
    ];
    return AlertDialog(
      title: Text(assignment.name),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (assignment.description != null) ...[
                Text(
                  assignment.description!,
                  style: TextStyle(fontSize: 12, color: _muted),
                ),
                const SizedBox(height: 12),
              ],
              for (final (label, value) in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 110,
                        child: Text(
                          label,
                          style: TextStyle(fontSize: 12, color: _muted),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          value,
                          style: TextStyle(fontSize: 12, color: _ink),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              Text(
                'RECENT ENTRIES',
                style: TextStyle(
                  fontSize: 9,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                  color: _subtle,
                ),
              ),
              const SizedBox(height: 6),
              if (recent.isEmpty)
                Text(
                  'No time logged yet.',
                  style: TextStyle(fontSize: 12, color: _muted),
                ),
              for (final entry in recent.take(5))
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: _border)),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 90,
                        child: Text(
                          DateFormat('EEE d MMM').format(entry.startedAt),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _ink,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          entry.description ?? entry.type.label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: _muted),
                        ),
                      ),
                      Text(
                        entry.isRunning
                            ? 'Running'
                            : _hours(entry.duration.inMinutes / 60),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _ink,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            onEdit();
          },
          child: const Text('Edit'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
