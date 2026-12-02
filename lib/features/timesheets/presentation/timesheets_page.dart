import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../clients/domain/client.dart';
import '../../holidays/application/public_holiday_providers.dart';
import '../../reports/domain/entries_csv.dart';
import '../../reports/presentation/reports_page.dart';
import '../../settings/application/settings_providers.dart';
import '../../settings/domain/user_settings.dart';
import '../../time_tracking/application/time_tracking_providers.dart';
import '../../time_tracking/domain/time_entry.dart';
import '../../work/application/work_providers.dart';
import '../../work/domain/assignment.dart';
import '../../work/domain/project.dart';
import '../../time_tracking/presentation/time_entry_dialog.dart';
import '../../time_tracking/presentation/timer_controls.dart';
import '../application/timesheet_import_providers.dart';
import '../domain/timesheet_file.dart';
import 'generate_timesheet_dialog.dart';
import 'timesheet_import_dialog.dart';
import 'timesheet_styles.dart';

/// Which page this is: both show the month's entries, as in the design.
enum EntriesPageKind {
  timesheets(
    breadcrumb: 'TIMESHEETS',
    title: 'Timesheets',
    subtitle: 'Your complete work record, ready to review or export.',
    cardTitle: 'Monthly timesheet',
  ),
  timeTracking(
    breadcrumb: 'TIME TRACKING',
    title: 'Time tracking',
    subtitle: 'Every hour, accounted for.',
    cardTitle: 'Time entries',
  );

  const EntriesPageKind({
    required this.breadcrumb,
    required this.title,
    required this.subtitle,
    required this.cardTitle,
  });

  final String breadcrumb;
  final String title;
  final String subtitle;
  final String cardTitle;
}

class TimesheetsPage extends ConsumerStatefulWidget {
  const TimesheetsPage({this.initialMonth, super.key})
    : kind = EntriesPageKind.timesheets;

  /// The Time tracking page: the same month view plus timer controls.
  const TimesheetsPage.timeTracking({this.initialMonth, super.key})
    : kind = EntriesPageKind.timeTracking;

  final EntriesPageKind kind;

  /// Month to open on (any day in it); defaults to the current month.
  final DateTime? initialMonth;

  @override
  ConsumerState<TimesheetsPage> createState() => _TimesheetsPageState();
}

class _TimesheetsPageState extends ConsumerState<TimesheetsPage> {
  late DateTime _month = DateTime(
    (widget.initialMonth ?? DateTime.now()).year,
    (widget.initialMonth ?? DateTime.now()).month,
  );
  String _search = '';

  /// Selected client id; null shows all clients.
  String? _clientId;
  bool _exporting = false;

  Future<void> _export(List<TimeEntry> entries) async {
    final messenger = ScaffoldMessenger.of(context);
    final label = DateFormat('yyyy-MM').format(_month);
    setState(() => _exporting = true);
    try {
      final csv = entriesCsv(
        year: _month.year,
        entries: entries,
        assignments: ref.read(assignmentsProvider).valueOrNull ?? const [],
        projects: ref.read(projectsProvider).valueOrNull ?? const [],
        clients: ref.read(workClientsProvider).valueOrNull ?? const [],
      );
      final saved = await ref.read(reportFileSaverProvider)(
        'tempo-time-entries-$label.csv',
        Uint8List.fromList(utf8.encode('\uFEFF$csv')),
      );
      if (saved) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Exported ${entries.length} '
              'entr${entries.length == 1 ? 'y' : 'ies'} for '
              '${DateFormat.yMMMM().format(_month)}.',
            ),
          ),
        );
      }
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $error')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _generate() async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showGenerateTimesheetDialog(context, month: _month);
    if (result == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          result.saved
              ? 'Generated ${result.file.fileName}.'
              : 'Generated ${result.file.fileName}; it is in the timesheet '
                    'files below.',
        ),
      ),
    );
  }

  void _shiftMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  Future<void> _import() async {
    final result = await showDialog<TimesheetImportResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const TimesheetImportDialog(),
    );
    if (result == null || !mounted) return;
    setState(() => _month = DateTime(result.year, result.month));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${result.replaced ? 'Replaced the previous import: imported' : 'Imported'} '
          '${result.entryCount} '
          'entr${result.entryCount == 1 ? 'y' : 'ies'} '
          '(${formatHours(result.hours)})'
          '${result.leaveDays > 0 ? ' and booked ${result.leaveDays} vacation '
                    'day${result.leaveDays == 1 ? '' : 's'}' : ''}.',
        ),
      ),
    );
  }

  Future<void> _delete(TimeEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete entry?'),
        content: Text(
          '${ref.read(settingsProvider).dateFormat.format(entry.startedAt)} · '
          '${formatHours(entry.duration.inMinutes / 60)} '
          '${entry.type.label.toLowerCase()}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: tsDanger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(timeEntryRepositoryProvider).deleteTimeEntry(entry.id);
  }

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(timeEntriesProvider);
    final assignments =
        ref.watch(assignmentsProvider).valueOrNull ?? const <Assignment>[];
    final projects =
        ref.watch(projectsProvider).valueOrNull ?? const <Project>[];
    final clients =
        ref.watch(workClientsProvider).valueOrNull ?? const <Client>[];
    final lookup = _Lookup(assignments, projects, clients);

    final monthEntries =
        (entriesAsync.valueOrNull ?? const <TimeEntry>[])
            .where(
              (entry) =>
                  entry.startedAt.year == _month.year &&
                  entry.startedAt.month == _month.month,
            )
            .toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final monthClients =
        {for (final entry in monthEntries) ?lookup.clientId(entry.assignmentId)}
            .map((id) => (id, lookup.clientNameById(id) ?? 'No client'))
            .toList()
          ..sort((a, b) => a.$2.compareTo(b.$2));
    final query = _search.trim().toLowerCase();
    final visibleEntries = monthEntries.where((entry) {
      if (_clientId != null &&
          lookup.clientId(entry.assignmentId) != _clientId) {
        return false;
      }
      if (query.isEmpty) return true;
      return [
        lookup.assignmentName(entry.assignmentId),
        lookup.clientName(entry.assignmentId) ?? '',
        entry.description ?? '',
        entry.type.label,
      ].any((text) => text.toLowerCase().contains(query));
    }).toList();
    final filtering = query.isNotEmpty || _clientId != null;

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
                _Header(kind: widget.kind),
                const SizedBox(height: 24),
                _Stats(
                  month: _month,
                  entries: monthEntries,
                  settings: ref.watch(settingsProvider),
                  holidays: ref.watch(publicHolidayDatesProvider(_month.year)),
                ),
                const SizedBox(height: 16),
                const RunningTimerBar(),
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _TableHeader(
                        title: widget.kind.cardTitle,
                        onStartTimer:
                            widget.kind == EntriesPageKind.timeTracking &&
                                ref.watch(runningEntryProvider) == null
                            ? () => startTimer(context, ref)
                            : null,
                        month: _month,
                        onPrevious: () => _shiftMonth(-1),
                        onNext: () => _shiftMonth(1),
                        onImport: _import,
                        onGenerate:
                            widget.kind == EntriesPageKind.timesheets &&
                                ref.watch(timesheetGenerationAvailableProvider)
                            ? _generate
                            : null,
                        onAdd: () {
                          final now = DateTime.now();
                          final current =
                              _month.year == now.year &&
                              _month.month == now.month;
                          showTimeEntryDialog(
                            context,
                            ref,
                            date: current ? now : _month,
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      _Filters(
                        clients: monthClients,
                        clientId: _clientId,
                        onSearch: (value) => setState(() => _search = value),
                        onClient: (id) => setState(() => _clientId = id),
                        exporting: _exporting,
                        onExport: visibleEntries.isEmpty
                            ? null
                            : () => _export(visibleEntries),
                      ),
                      const SizedBox(height: 16),
                      entriesAsync.when(
                        loading: () => const Padding(
                          padding: EdgeInsets.all(40),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                        error: (error, _) => Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Could not load time entries: $error',
                            style: const TextStyle(color: tsMuted),
                          ),
                        ),
                        data: (_) => visibleEntries.isEmpty
                            ? (filtering && monthEntries.isNotEmpty
                                  ? const _NoMatches()
                                  : _EmptyState(onImport: _import))
                            : _EntriesTable(
                                entries: visibleEntries,
                                lookup: lookup,
                                onDelete: _delete,
                                onEdit: (entry) => showTimeEntryDialog(
                                  context,
                                  ref,
                                  entry: entry,
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
                _FilesPanel(month: _month),
                const SizedBox(height: 16),
                const _QuickTip(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Lookup {
  _Lookup(
    List<Assignment> assignments,
    List<Project> projects,
    List<Client> clients,
  ) : _assignments = {for (final a in assignments) a.id: a},
      _projects = {for (final p in projects) p.id: p},
      _clients = {for (final c in clients) c.id: c};

  final Map<String, Assignment> _assignments;
  final Map<String, Project> _projects;
  final Map<String, Client> _clients;

  String assignmentName(String id) =>
      _assignments[id]?.name ?? 'Unknown assignment';

  String? clientId(String assignmentId) =>
      _projects[_assignments[assignmentId]?.projectId]?.clientId;

  String? clientNameById(String clientId) => _clients[clientId]?.name;

  String? clientName(String assignmentId) {
    final project = _projects[_assignments[assignmentId]?.projectId];
    return _clients[project?.clientId]?.name;
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.kind});

  final EntriesPageKind kind;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'WORKSPACE  /  ${kind.breadcrumb}',
        style: const TextStyle(
          fontSize: 10,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: tsSubtle,
        ),
      ),
      const SizedBox(height: 14),
      Text(
        kind.title,
        style: const TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.7,
          color: tsInk,
        ),
      ),
      const SizedBox(height: 6),
      Text(kind.subtitle, style: const TextStyle(fontSize: 13, color: tsMuted)),
    ],
  );
}

class _Stats extends StatelessWidget {
  const _Stats({
    required this.month,
    required this.entries,
    required this.settings,
    required this.holidays,
  });

  final DateTime month;
  final List<TimeEntry> entries;
  final UserSettings settings;
  final Set<DateTime> holidays;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final workdays = settings.workingDaysInMonth(month, holidays: holidays);
    final loggedDates = {
      for (final entry in entries)
        DateTime(
          entry.startedAt.year,
          entry.startedAt.month,
          entry.startedAt.day,
        ),
    };
    final logged = entries.fold<double>(
      0,
      (sum, entry) => sum + entry.duration.inMinutes / 60,
    );
    final expected = settings.expectedHoursInMonth(month, holidays: holidays);
    final elapsed = workdays.where((day) => !day.isAfter(todayDate)).toList();
    final missing = elapsed.where((day) => !loggedDates.contains(day)).length;
    final registered = workdays.where(loggedDates.contains).length;
    final fraction = expected == 0 ? 0.0 : (logged / expected).clamp(0.0, 1.0);

    final loggedCard = SectionCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Label('LOGGED THIS MONTH'),
                const SizedBox(height: 14),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: logged.toStringAsFixed(1)),
                      const TextSpan(
                        text: ' h',
                        style: TextStyle(fontSize: 13, color: tsMuted),
                      ),
                    ],
                  ),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: tsInk,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'of ${expected.toStringAsFixed(0)} hours expected',
                  style: const TextStyle(fontSize: 11, color: tsMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: fraction,
                    minHeight: 6,
                    backgroundColor: const Color(0xFFF0F1F5),
                    color: tsPurple,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${(fraction * 100).round()}% of monthly target',
                  style: const TextStyle(fontSize: 10, color: tsMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final statusCard = SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: _Label('REGISTRATION STATUS')),
              if (missing > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF4E5),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '$missing day${missing == 1 ? '' : 's'} missing',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: tsWarning,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '$registered'),
                TextSpan(
                  text: ' / ${workdays.length} workdays',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    color: tsMuted,
                  ),
                ),
              ],
            ),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: tsInk,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final day in workdays)
                _DayChip(
                  day: day.day,
                  state: loggedDates.contains(day)
                      ? _DayState.logged
                      : day.isAfter(todayDate)
                      ? _DayState.future
                      : _DayState.missing,
                ),
            ],
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 760) {
          return Column(
            children: [loggedCard, const SizedBox(height: 16), statusCard],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 4, child: loggedCard),
              const SizedBox(width: 16),
              Expanded(flex: 5, child: statusCard),
            ],
          ),
        );
      },
    );
  }
}

enum _DayState { logged, missing, future }

class _DayChip extends StatelessWidget {
  const _DayChip({required this.day, required this.state});

  final int day;
  final _DayState state;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (state) {
      _DayState.logged => (const Color(0xFFEEECFD), tsPurple),
      _DayState.missing => (const Color(0xFFFFF4E5), tsWarning),
      _DayState.future => (const Color(0xFFF4F5F8), tsSubtle),
    };
    return Container(
      width: 22,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text('$day', style: TextStyle(fontSize: 9, color: foreground)),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 9,
      letterSpacing: 1.1,
      fontWeight: FontWeight.w700,
      color: tsMuted,
    ),
  );
}

class _TableHeader extends StatelessWidget {
  const _TableHeader({
    required this.title,
    required this.onStartTimer,
    required this.onAdd,
    required this.month,
    required this.onPrevious,
    required this.onNext,
    required this.onImport,
    this.onGenerate,
  });

  final DateTime month;

  /// Shown as "Generate" when set (Timesheets page).
  final VoidCallback? onGenerate;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onImport;
  final VoidCallback onAdd;
  final String title;

  /// Shown as "Start timer" when set (Time tracking, no timer running).
  final VoidCallback? onStartTimer;

  @override
  Widget build(BuildContext context) {
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: tsInk,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Review and update your work registrations',
          style: TextStyle(fontSize: 11, color: tsMuted),
        ),
      ],
    );
    final importButton = OutlinedButton.icon(
      onPressed: onImport,
      style: OutlinedButton.styleFrom(
        foregroundColor: tsInk,
        side: const BorderSide(color: tsBorder),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: const Icon(Icons.file_download_outlined, size: 17),
      label: const Text(
        'Import',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
    final monthNav = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _NavButton(
          icon: Icons.chevron_left,
          tooltip: 'Previous month',
          onPressed: onPrevious,
        ),
        SizedBox(
          width: 130,
          child: Text(
            DateFormat.yMMMM().format(month),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: tsInk,
            ),
          ),
        ),
        _NavButton(
          icon: Icons.chevron_right,
          tooltip: 'Next month',
          onPressed: onNext,
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final actions = Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                if (onStartTimer != null)
                  OutlinedButton.icon(
                    onPressed: onStartTimer,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tsInk,
                      side: const BorderSide(color: tsBorder),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text(
                      'Start timer',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                importButton,
                if (onGenerate != null)
                  OutlinedButton.icon(
                    onPressed: onGenerate,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tsInk,
                      side: const BorderSide(color: tsBorder),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.description_outlined, size: 17),
                    label: const Text(
                      'Generate',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                FilledButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add, size: 17),
                  label: const Text('Add entry'),
                ),
              ],
            );
            if (constraints.maxWidth < 640) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [heading, const SizedBox(height: 14), actions],
              );
            }
            return Row(
              children: [
                Expanded(child: heading),
                const SizedBox(width: 12),
                actions,
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Align(alignment: Alignment.centerLeft, child: monthNav),
      ],
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 30,
    height: 30,
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        side: const BorderSide(color: tsBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
      icon: Icon(icon, size: 16, color: tsMuted),
    ),
  );
}

class _EntriesTable extends StatelessWidget {
  const _EntriesTable({
    required this.entries,
    required this.lookup,
    required this.onDelete,
    required this.onEdit,
  });

  final List<TimeEntry> entries;
  final _Lookup lookup;
  final ValueChanged<TimeEntry> onDelete;
  final ValueChanged<TimeEntry> onEdit;

  @override
  Widget build(BuildContext context) {
    final total = entries.fold<double>(
      0,
      (sum, entry) => sum + entry.duration.inMinutes / 60,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide) const _HeaderRow(),
            for (final entry in entries)
              wide
                  ? _EntryRow(
                      entry: entry,
                      lookup: lookup,
                      onDelete: onDelete,
                      onEdit: onEdit,
                    )
                  : _EntryTile(
                      entry: entry,
                      lookup: lookup,
                      onDelete: onDelete,
                      onEdit: onEdit,
                    ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Showing ${entries.length} '
                      'entr${entries.length == 1 ? 'y' : 'ies'}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, color: tsMuted),
                    ),
                  ),
                  const Text(
                    'Month total  ',
                    style: TextStyle(fontSize: 10, color: tsMuted),
                  ),
                  Text(
                    formatHours(total),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: tsInk,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

const _columnFlex = [2, 4, 3, 5, 3, 2];

class _HeaderRow extends StatelessWidget {
  const _HeaderRow();

  @override
  Widget build(BuildContext context) {
    const labels = [
      'DATE',
      'ASSIGNMENT',
      'CLIENT',
      'DESCRIPTION',
      'TYPE',
      'HOURS',
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: tsBorder)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              flex: _columnFlex[i],
              child: Text(
                labels[i],
                textAlign: i == labels.length - 1
                    ? TextAlign.right
                    : TextAlign.left,
                style: const TextStyle(
                  fontSize: 9,
                  letterSpacing: 1,
                  fontWeight: FontWeight.w700,
                  color: tsSubtle,
                ),
              ),
            ),
          const SizedBox(width: 84),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.lookup,
    required this.onDelete,
    required this.onEdit,
  });

  final TimeEntry entry;
  final _Lookup lookup;
  final ValueChanged<TimeEntry> onDelete;
  final ValueChanged<TimeEntry> onEdit;

  @override
  Widget build(BuildContext context) {
    const cell = TextStyle(fontSize: 11, color: tsMuted);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: tsBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: _columnFlex[0],
            child: Text(
              DateFormat.MMMd().format(entry.startedAt),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: tsInk,
              ),
            ),
          ),
          Expanded(
            flex: _columnFlex[1],
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: tsPurple,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    lookup.assignmentName(entry.assignmentId),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: tsInk,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: _columnFlex[2],
            child: Text(
              lookup.clientName(entry.assignmentId) ?? '—',
              overflow: TextOverflow.ellipsis,
              style: cell,
            ),
          ),
          Expanded(
            flex: _columnFlex[3],
            child: Text(
              entry.description ?? '—',
              overflow: TextOverflow.ellipsis,
              style: cell,
            ),
          ),
          Expanded(
            flex: _columnFlex[4],
            child: Align(
              alignment: Alignment.centerLeft,
              child: TypeChip(type: entry.type),
            ),
          ),
          Expanded(
            flex: _columnFlex[5],
            child: Text(
              entry.isRunning
                  ? 'Running'
                  : formatHours(entry.duration.inMinutes / 60),
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: tsInk,
              ),
            ),
          ),
          SizedBox(
            width: 84,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Edit entry',
                  visualDensity: VisualDensity.compact,
                  onPressed: entry.isRunning ? null : () => onEdit(entry),
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 16,
                    color: tsSubtle,
                  ),
                ),
                IconButton(
                  tooltip: 'Delete entry',
                  visualDensity: VisualDensity.compact,
                  onPressed: entry.isRunning ? null : () => onDelete(entry),
                  icon: const Icon(Icons.close, size: 16, color: tsSubtle),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.entry,
    required this.lookup,
    required this.onDelete,
    required this.onEdit,
  });

  final TimeEntry entry;
  final _Lookup lookup;
  final ValueChanged<TimeEntry> onDelete;
  final ValueChanged<TimeEntry> onEdit;

  @override
  Widget build(BuildContext context) {
    final client = lookup.clientName(entry.assignmentId);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: tsBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${DateFormat.MMMd().format(entry.startedAt)} · '
                  '${lookup.assignmentName(entry.assignmentId)}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: tsInk,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  [?client, ?entry.description].join(' · ').ifEmpty('—'),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: tsMuted),
                ),
                const SizedBox(height: 6),
                TypeChip(type: entry.type),
              ],
            ),
          ),
          Text(
            entry.isRunning
                ? 'Running'
                : formatHours(entry.duration.inMinutes / 60),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: tsInk,
            ),
          ),
          IconButton(
            tooltip: 'Edit entry',
            visualDensity: VisualDensity.compact,
            onPressed: entry.isRunning ? null : () => onEdit(entry),
            icon: const Icon(Icons.edit_outlined, size: 16, color: tsSubtle),
          ),
          IconButton(
            tooltip: 'Delete entry',
            visualDensity: VisualDensity.compact,
            onPressed: entry.isRunning ? null : () => onDelete(entry),
            icon: const Icon(Icons.close, size: 16, color: tsSubtle),
          ),
        ],
      ),
    );
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onImport});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: Column(
      children: [
        const Icon(Icons.receipt_long_outlined, size: 34, color: tsSubtle),
        const SizedBox(height: 12),
        const Text(
          'No entries this month',
          style: TextStyle(fontWeight: FontWeight.w700, color: tsInk),
        ),
        const SizedBox(height: 6),
        const Text(
          'Track time, or import a timesheet you filled in elsewhere.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: tsMuted),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: onImport,
          icon: const Icon(Icons.file_download_outlined, size: 17),
          label: const Text('Import timesheet'),
        ),
      ],
    ),
  );
}

class _Filters extends StatelessWidget {
  const _Filters({
    required this.clients,
    required this.clientId,
    required this.onSearch,
    required this.onClient,
    required this.exporting,
    required this.onExport,
  });

  /// (client id, name) pairs with entries this month.
  final List<(String, String)> clients;
  final String? clientId;
  final ValueChanged<String> onSearch;
  final ValueChanged<String?> onClient;
  final bool exporting;
  final VoidCallback? onExport;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 10,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      SizedBox(
        width: 240,
        child: TextField(
          onChanged: onSearch,
          style: const TextStyle(fontSize: 12),
          decoration: const InputDecoration(
            isDense: true,
            hintText: 'Search entries',
            prefixIcon: Icon(Icons.search, size: 18),
          ),
        ),
      ),
      Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          border: Border.all(color: tsBorder),
          borderRadius: BorderRadius.circular(8),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String?>(
            value: clients.any((c) => c.$1 == clientId) ? clientId : null,
            icon: const Icon(Icons.expand_more, size: 16, color: tsMuted),
            style: const TextStyle(fontSize: 12, color: tsInk),
            items: [
              const DropdownMenuItem(value: null, child: Text('All clients')),
              for (final (id, name) in clients)
                DropdownMenuItem(value: id, child: Text(name)),
            ],
            onChanged: onClient,
          ),
        ),
      ),
      OutlinedButton.icon(
        onPressed: exporting ? null : onExport,
        style: OutlinedButton.styleFrom(
          foregroundColor: tsInk,
          side: const BorderSide(color: tsBorder),
          minimumSize: const Size(0, 40),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        icon: const Icon(Icons.file_download_outlined, size: 17),
        label: const Text(
          'Export',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    ],
  );
}

class _NoMatches extends StatelessWidget {
  const _NoMatches();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 32),
    child: Column(
      children: [
        Icon(Icons.search_off, size: 30, color: tsSubtle),
        SizedBox(height: 10),
        Text(
          'No entries match your search or filter',
          style: TextStyle(fontWeight: FontWeight.w700, color: tsInk),
        ),
      ],
    ),
  );
}

class _QuickTip extends StatelessWidget {
  const _QuickTip();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
    decoration: BoxDecoration(
      color: const Color(0xFFFAF9FF),
      border: Border.all(color: const Color(0xFFE9E7F5)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        const Icon(Icons.auto_awesome_outlined, size: 18, color: tsPurple),
        const SizedBox(width: 12),
        const Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Quick tip  ',
                  style: TextStyle(fontWeight: FontWeight.w700, color: tsInk),
                ),
                TextSpan(
                  text:
                      'Use a saved template to log a full workday with one '
                      'click.',
                ),
              ],
            ),
            style: TextStyle(fontSize: 11, color: tsMuted),
          ),
        ),
        TextButton(
          onPressed: () => context.go('/templates'),
          child: const Text('Browse templates', style: TextStyle(fontSize: 11)),
        ),
      ],
    ),
  );
}

/// The month's archived timesheet files, with downloads. Hidden when the
/// month has none.
class _FilesPanel extends ConsumerWidget {
  const _FilesPanel({required this.month});

  final DateTime month;

  Future<void> _download(
    BuildContext context,
    WidgetRef ref,
    TimesheetFile file,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await ref
          .read(timesheetArchiveProvider)
          .download(file.storagePath);
      await ref.read(reportFileSaverProvider)(file.fileName, bytes);
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not download ${file.fileName}: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final files =
        ref.watch(timesheetFilesProvider(month)).valueOrNull ??
        const <TimesheetFile>[];
    if (files.isEmpty) return const SizedBox.shrink();
    final stamp = DateFormat.yMMMd().add_Hm();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Timesheet files',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: tsInk,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Files imported and generated for '
              '${DateFormat.yMMMM().format(month)}. A new import or '
              'timesheet replaces the current one; earlier files stay here.',
              style: const TextStyle(fontSize: 11, color: tsMuted),
            ),
            const SizedBox(height: 8),
            for (final file in files)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: tsBorder)),
                ),
                child: Row(
                  children: [
                    Icon(
                      file.kind == TimesheetFileKind.imported
                          ? Icons.upload_file_outlined
                          : Icons.description_outlined,
                      size: 20,
                      color: file.status == TimesheetFileStatus.active
                          ? tsPurple
                          : tsSubtle,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            file.fileName,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: file.status == TimesheetFileStatus.active
                                  ? tsInk
                                  : tsMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              '${file.kind == TimesheetFileKind.imported ? 'Imported' : 'Generated'} '
                                  '${stamp.format(file.createdAt)}',
                              if (file.kind == TimesheetFileKind.imported)
                                '${file.entryCount} '
                                    'entr${file.entryCount == 1 ? 'y' : 'ies'}',
                            ].join(' · '),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              color: tsMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _FileStatus(file: file),
                    IconButton(
                      tooltip: 'Download ${file.fileName}',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _download(context, ref, file),
                      icon: const Icon(
                        Icons.file_download_outlined,
                        size: 18,
                        color: tsMuted,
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
}

class _FileStatus extends StatelessWidget {
  const _FileStatus({required this.file});

  final TimesheetFile file;

  @override
  Widget build(BuildContext context) {
    final current = file.status == TimesheetFileStatus.active;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: current ? const Color(0xFFF0EEFF) : const Color(0xFFF2F3F6),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        current ? 'Current' : 'Replaced',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: current ? tsPurple : tsMuted,
        ),
      ),
    );
  }
}
