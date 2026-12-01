import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../work/application/work_providers.dart';
import '../../work/domain/assignment.dart';
import '../../work/domain/project.dart';
import '../application/time_tracking_providers.dart';
import '../domain/time_entry.dart';

const _purple = Color(0xFF5A4BE5);
const _ink = Color(0xFF20222D);
const _muted = Color(0xFF858A9B);
const _border = Color(0xFFE6E8EF);

class TimeTrackingPage extends ConsumerStatefulWidget {
  const TimeTrackingPage({super.key});

  @override
  ConsumerState<TimeTrackingPage> createState() => _TimeTrackingPageState();
}

class _TimeTrackingPageState extends ConsumerState<TimeTrackingPage> {
  late DateTime _weekStart;

  @override
  void initState() {
    super.initState();
    _weekStart = _startOfWeek(DateTime.now());
  }

  DateTime _startOfWeek(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return day.subtract(Duration(days: day.weekday - DateTime.monday));
  }

  DateTime get _weekEnd => _weekStart.add(const Duration(days: 7));

  Future<void> _startTimer(List<Assignment> assignments) async {
    final active = assignments.where((item) => !item.isArchived).toList();
    if (active.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create an active assignment before tracking time.'),
        ),
      );
      return;
    }
    var selectedId = active.first.id;
    final description = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Start a timer'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedId,
                  decoration: const InputDecoration(labelText: 'Assignment'),
                  items: [
                    for (final item in active)
                      DropdownMenuItem(value: item.id, child: Text(item.name)),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedId = value);
                    }
                  },
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: description,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'What are you working on?',
                    hintText: 'Optional description',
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
              child: const Text('Start timer'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      try {
        await ref
            .read(timeEntryRepositoryProvider)
            .startTimer(
              assignmentId: selectedId,
              description: description.text,
            );
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not start timer: $error')),
          );
        }
      }
    }
    description.dispose();
  }

  Future<void> _stopTimer(TimeEntry entry) async {
    try {
      await ref.read(timeEntryRepositoryProvider).stopTimer(entry.id);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not stop timer: $error')));
      }
    }
  }

  Future<void> _addManualEntry(List<Assignment> assignments) async {
    final active = assignments.where((item) => !item.isArchived).toList();
    if (active.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create an active assignment before adding time.'),
        ),
      );
      return;
    }
    var selectedId = active.first.id;
    var selectedType = TimeEntryType.worked;
    var date = DateTime.now();
    var start = const TimeOfDay(hour: 9, minute: 0);
    var end = const TimeOfDay(hour: 17, minute: 0);
    final description = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add time entry'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedId,
                    decoration: const InputDecoration(labelText: 'Assignment'),
                    items: [
                      for (final item in active)
                        DropdownMenuItem(
                          value: item.id,
                          child: Text(item.name),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => selectedId = value);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<TimeEntryType>(
                    initialValue: selectedType,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: [
                      for (final type in TimeEntryType.values)
                        DropdownMenuItem(
                          value: type,
                          child: Text(type.label),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => selectedType = value);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: description,
                    decoration: const InputDecoration(
                      labelText: 'Description (optional)',
                    ),
                  ),
                  const SizedBox(height: 16),
                  _DialogChoice(
                    label: 'Date',
                    value: DateFormat.yMMMd().format(date),
                    icon: Icons.calendar_today_outlined,
                    onTap: () async {
                      final value = await showDatePicker(
                        context: dialogContext,
                        initialDate: date,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (value != null) {
                        setDialogState(() => date = value);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _DialogChoice(
                          label: 'Start',
                          value: start.format(context),
                          icon: Icons.play_arrow_rounded,
                          onTap: () async {
                            final value = await showTimePicker(
                              context: dialogContext,
                              initialTime: start,
                            );
                            if (value != null) {
                              setDialogState(() => start = value);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _DialogChoice(
                          label: 'End',
                          value: end.format(context),
                          icon: Icons.stop_rounded,
                          onTap: () async {
                            final value = await showTimePicker(
                              context: dialogContext,
                              initialTime: end,
                            );
                            if (value != null) {
                              setDialogState(() => end = value);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Add entry'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      final startedAt = DateTime(
        date.year,
        date.month,
        date.day,
        start.hour,
        start.minute,
      );
      final endedAt = DateTime(
        date.year,
        date.month,
        date.day,
        end.hour,
        end.minute,
      );
      if (!endedAt.isAfter(startedAt)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('The end time must be after the start time.'),
            ),
          );
        }
      } else {
        try {
          await ref
              .read(timeEntryRepositoryProvider)
              .createTimeEntry(
                assignmentId: selectedId,
                startedAt: startedAt,
                endedAt: endedAt,
                description: description.text,
                type: selectedType,
              );
        } catch (error) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Could not add time entry: $error')),
            );
          }
        }
      }
    }
    description.dispose();
  }

  Future<void> _deleteEntry(TimeEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete time entry?'),
        content: const Text('This time entry will be permanently deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await ref.read(timeEntryRepositoryProvider).deleteTimeEntry(entry.id);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not delete time entry: $error')),
          );
        }
      }
    }
  }

  String _duration(Duration value) {
    final hours = value.inHours;
    final minutes = value.inMinutes.remainder(60);
    return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
  }

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(timeEntriesProvider);
    final assignmentsAsync = ref.watch(assignmentsProvider);
    final projectsAsync = ref.watch(projectsProvider);
    final entries = entriesAsync.valueOrNull ?? const <TimeEntry>[];
    final assignments = assignmentsAsync.valueOrNull ?? const <Assignment>[];
    final projects = projectsAsync.valueOrNull ?? const <Project>[];
    final assignmentById = {for (final item in assignments) item.id: item};
    final projectById = {for (final item in projects) item.id: item};
    final runningEntries = entries.where((entry) => entry.isRunning).toList();
    final activeEntry = runningEntries.isEmpty ? null : runningEntries.first;
    final weekEntries = entries
        .where(
          (entry) =>
              !entry.startedAt.isBefore(_weekStart) &&
              entry.startedAt.isBefore(_weekEnd),
        )
        .toList();
    final completed = weekEntries.where((entry) => !entry.isRunning).toList();
    final totalMinutes = completed.fold<int>(
      0,
      (sum, entry) => sum + entry.duration.inMinutes,
    );
    final billableMinutes = completed
        .where(
          (entry) => assignmentById[entry.assignmentId]?.isBillable ?? false,
        )
        .fold<int>(0, (sum, entry) => sum + entry.duration.inMinutes);
    final grouped = <DateTime, List<TimeEntry>>{};
    for (final entry in weekEntries) {
      final day = DateTime(
        entry.startedAt.year,
        entry.startedAt.month,
        entry.startedAt.day,
      );
      grouped.putIfAbsent(day, () => []).add(entry);
    }
    final days = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    return ColoredBox(
      color: const Color(0xFFF7F8FC),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(32, 30, 32, 40),
        children: [
          const Text(
            'WORKSPACE  /  TIME TRACKING',
            style: TextStyle(
              fontSize: 9,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w700,
              color: Color(0xFFA0A4B1),
            ),
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 560;
              const heading = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Time tracking',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.7,
                      color: _ink,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Track your work and keep your timesheets up to date.',
                    style: TextStyle(fontSize: 13, color: _muted),
                  ),
                ],
              );
              final actions = Wrap(
                spacing: 9,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _addManualEntry(assignments),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add time'),
                  ),
                  FilledButton.icon(
                    onPressed: activeEntry == null
                        ? () => _startTimer(assignments)
                        : null,
                    icon: const Icon(Icons.play_arrow_rounded, size: 19),
                    label: const Text('Start timer'),
                  ),
                ],
              );
              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [heading, const SizedBox(height: 16), actions],
                );
              }
              return Row(
                children: [
                  Expanded(child: heading),
                  actions,
                ],
              );
            },
          ),
          const SizedBox(height: 22),
          if (activeEntry != null)
            _RunningTimerCard(
              entry: activeEntry,
              assignmentName:
                  assignmentById[activeEntry.assignmentId]?.name ??
                  'Unknown assignment',
              onStop: () => _stopTimer(activeEntry),
            ),
          if (activeEntry != null) const SizedBox(height: 16),
          _WeekSelector(
            weekStart: _weekStart,
            weekEnd: _weekEnd,
            onPrevious: () => setState(
              () => _weekStart = _weekStart.subtract(const Duration(days: 7)),
            ),
            onNext: () => setState(
              () => _weekStart = _weekStart.add(const Duration(days: 7)),
            ),
            onToday: () =>
                setState(() => _weekStart = _startOfWeek(DateTime.now())),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 760
                  ? 3
                  : constraints.maxWidth >= 500
                  ? 2
                  : 1;
              final width =
                  (constraints.maxWidth - 24 * (columns - 1)) / columns;
              final stats = [
                _TimeStat(
                  label: 'Tracked this week',
                  value: _duration(Duration(minutes: totalMinutes)),
                  icon: Icons.schedule,
                  tint: _purple,
                  background: const Color(0xFFEFEDFF),
                ),
                _TimeStat(
                  label: 'Billable time',
                  value: _duration(Duration(minutes: billableMinutes)),
                  icon: Icons.payments_outlined,
                  tint: const Color(0xFF438B78),
                  background: const Color(0xFFEAF6F1),
                ),
                _TimeStat(
                  label: 'Time entries',
                  value: '${weekEntries.length}',
                  icon: Icons.list_alt_outlined,
                  tint: const Color(0xFF5682D9),
                  background: const Color(0xFFEAF1FF),
                ),
              ];
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final stat in stats)
                    SizedBox(
                      width: width,
                      child: _TimeStatCard(stat: stat),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: _border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: entriesAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(36),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, stack) => Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Unable to load time entries: $error'),
              ),
              data: (_) => assignmentsAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, stack) =>
                    Text('Unable to load assignments: $error'),
                data: (_) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'TIME ENTRIES',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 1.1,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${weekEntries.length} entries',
                          style: const TextStyle(fontSize: 11, color: _muted),
                        ),
                      ],
                    ),
                    const Divider(height: 26),
                    if (days.isEmpty)
                      const _TimeEmptyState()
                    else
                      for (final day in days) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 6, bottom: 8),
                          child: Text(
                            DateFormat('EEEE, d MMMM').format(day),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                        ),
                        for (final entry
                            in (grouped[day]!..sort(
                              (a, b) => b.startedAt.compareTo(a.startedAt),
                            )))
                          _TimeEntryTile(
                            entry: entry,
                            assignment: assignmentById[entry.assignmentId],
                            project: assignmentById[entry.assignmentId] == null
                                ? null
                                : projectById[assignmentById[entry
                                          .assignmentId]!
                                      .projectId],
                            durationLabel: entry.isRunning
                                ? 'Running'
                                : _duration(entry.duration),
                            onDelete: entry.isRunning
                                ? null
                                : () => _deleteEntry(entry),
                          ),
                        const SizedBox(height: 10),
                      ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeStat {
  const _TimeStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.tint,
    required this.background,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color tint;
  final Color background;
}

class _TimeStatCard extends StatelessWidget {
  const _TimeStatCard({required this.stat});
  final _TimeStat stat;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: stat.background,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(stat.icon, color: stat.tint, size: 19),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                stat.label,
                style: const TextStyle(fontSize: 11, color: _muted),
              ),
              const SizedBox(height: 3),
              Text(
                stat.value,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _WeekSelector extends StatelessWidget {
  const _WeekSelector({
    required this.weekStart,
    required this.weekEnd,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });
  final DateTime weekStart;
  final DateTime weekEnd;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Icon(Icons.calendar_month_outlined, color: _muted, size: 19),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          '${DateFormat('d MMM').format(weekStart)} – ${DateFormat('d MMM yyyy').format(weekEnd.subtract(const Duration(days: 1)))}',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
      ),
      TextButton(onPressed: onToday, child: const Text('Today')),
      IconButton(
        onPressed: onPrevious,
        tooltip: 'Previous week',
        icon: const Icon(Icons.chevron_left),
      ),
      IconButton(
        onPressed: onNext,
        tooltip: 'Next week',
        icon: const Icon(Icons.chevron_right),
      ),
    ],
  );
}

class _RunningTimerCard extends StatelessWidget {
  const _RunningTimerCard({
    required this.entry,
    required this.assignmentName,
    required this.onStop,
  });
  final TimeEntry entry;
  final String assignmentName;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: const Color(0xFFF2F0FF),
      border: Border.all(color: const Color(0xFFDED9FF)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.timer_outlined, color: _purple),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'TIMER RUNNING',
                style: TextStyle(
                  fontSize: 9,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                  color: _purple,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                assignmentName,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              if (entry.description?.isNotEmpty == true)
                Text(
                  entry.description!,
                  style: const TextStyle(fontSize: 11, color: _muted),
                ),
            ],
          ),
        ),
        StreamBuilder<int>(
          stream: Stream.periodic(const Duration(seconds: 1), (tick) => tick),
          builder: (context, snapshot) {
            final elapsed = DateTime.now().difference(entry.startedAt);
            final hours = elapsed.inHours.toString().padLeft(2, '0');
            final minutes = elapsed.inMinutes
                .remainder(60)
                .toString()
                .padLeft(2, '0');
            final seconds = elapsed.inSeconds
                .remainder(60)
                .toString()
                .padLeft(2, '0');
            return Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                '$hours:$minutes:$seconds',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: _purple,
                ),
              ),
            );
          },
        ),
        FilledButton.icon(
          onPressed: onStop,
          icon: const Icon(Icons.stop_rounded, size: 18),
          label: const Text('Stop'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFCE5252),
          ),
        ),
      ],
    ),
  );
}

class _TimeEntryTile extends StatelessWidget {
  const _TimeEntryTile({
    required this.entry,
    required this.assignment,
    required this.project,
    required this.durationLabel,
    required this.onDelete,
  });
  final TimeEntry entry;
  final Assignment? assignment;
  final Project? project;
  final String durationLabel;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Color(0xFFEDEEF3))),
    ),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: const Color(0xFFEFEDFF),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.work_outline, color: _purple, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                assignment?.name ?? 'Unknown assignment',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                children: [
                  Text(
                    project?.name ?? 'Unknown project',
                    style: const TextStyle(fontSize: 10, color: _muted),
                  ),
                  Text(
                    entry.type.label,
                    style: const TextStyle(
                      fontSize: 10,
                      color: _purple,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (entry.description?.isNotEmpty == true)
                    Text(
                      '·  ${entry.description}',
                      style: const TextStyle(fontSize: 10, color: _muted),
                    ),
                ],
              ),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${DateFormat.Hm().format(entry.startedAt)} – ${entry.endedAt == null ? 'now' : DateFormat.Hm().format(entry.endedAt!)}',
              style: const TextStyle(fontSize: 10, color: _muted),
            ),
            const SizedBox(height: 4),
            Text(
              durationLabel,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
          ],
        ),
        if (onDelete != null)
          IconButton(
            tooltip: 'Delete time entry',
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline, size: 18, color: _muted),
          ),
      ],
    ),
  );
}

class _TimeEmptyState extends StatelessWidget {
  const _TimeEmptyState();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 42, horizontal: 16),
    child: Column(
      children: [
        Icon(Icons.hourglass_empty_rounded, size: 36, color: Color(0xFFB3AEDF)),
        SizedBox(height: 12),
        Text(
          'No time entries this week',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'Start a timer or add a time entry manually to see your work here.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: _muted),
        ),
      ],
    ),
  );
}

class _DialogChoice extends StatelessWidget {
  const _DialogChoice({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(9),
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: _muted),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 10, color: _muted),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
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
      ),
    ),
  );
}
