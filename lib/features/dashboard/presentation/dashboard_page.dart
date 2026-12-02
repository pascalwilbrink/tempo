import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/chart_colors.dart';
import '../../auth/data/firebase_auth_service.dart';
import '../../budgets/application/budget_providers.dart';
import '../../budgets/domain/budget_balance.dart';
import '../../budgets/domain/money.dart';
import '../../clients/domain/client.dart';
import '../../holidays/application/public_holiday_providers.dart';
import '../../leave/application/leave_providers.dart';
import '../../leave/domain/leave_day.dart';
import '../../reports/domain/entries_csv.dart';
import '../../reports/domain/year_report.dart';
import '../../reports/presentation/reports_page.dart';
import '../../settings/application/settings_providers.dart';
import '../../settings/domain/user_settings.dart';
import '../../templates/application/template_providers.dart';
import '../../templates/domain/time_entry_template.dart';
import '../../templates/presentation/apply_template.dart';
import '../../time_tracking/application/time_tracking_providers.dart';
import '../../time_tracking/domain/time_entry.dart';
import '../../time_tracking/presentation/time_entry_dialog.dart';
import '../../timesheets/application/timesheet_import_providers.dart';
import '../../timesheets/domain/timesheet_status.dart';
import '../../timesheets/presentation/generate_timesheet_dialog.dart';
import '../../work/application/work_providers.dart';
import '../../work/domain/assignment.dart';
import '../../work/domain/project.dart';
import '../domain/dashboard_metrics.dart';

const _ink = Color(0xFF292D3D);
const _muted = Color(0xFF858A9A);
const _subtle = Color(0xFFA0A4B1);
const _purple = Color(0xFF5A4BE5);
const _border = Color(0xFFE9EAF0);
const _warning = Color(0xFFC8742A);

String _h(double hours, {int decimals = 1}) =>
    NumberFormat.decimalPatternDigits(decimalDigits: decimals).format(hours);

String _signed(double hours) => '${hours >= 0 ? '+' : '−'}${_h(hours.abs())}';

/// Everything the dashboard reads, gathered once per build.
class _Data {
  _Data(WidgetRef ref, this.now)
    : entries = ref.watch(timeEntriesProvider).valueOrNull ?? const [],
      assignments = ref.watch(assignmentsProvider).valueOrNull ?? const [],
      projects = ref.watch(projectsProvider).valueOrNull ?? const [],
      clients = ref.watch(workClientsProvider).valueOrNull ?? const [],
      settings = ref.watch(settingsProvider),
      holidays = {
        ...ref.watch(publicHolidayDatesProvider(now.year)),
        ...ref.watch(publicHolidayDatesProvider(now.year - 1)),
      },
      leaveThisYear =
          ref.watch(leaveDaysProvider(now.year)).valueOrNull ?? const [],
      leaveLastYear =
          ref.watch(leaveDaysProvider(now.year - 1)).valueOrNull ?? const [];

  final DateTime now;
  final List<TimeEntry> entries;
  final List<Assignment> assignments;
  final List<Project> projects;
  final List<Client> clients;
  final UserSettings settings;
  final Set<DateTime> holidays;
  final List<LeaveDay> leaveThisYear;
  final List<LeaveDay> leaveLastYear;

  late final assignmentById = {for (final a in assignments) a.id: a};
  late final projectById = {for (final p in projects) p.id: p};
  late final clientById = {for (final c in clients) c.id: c};

  String? clientIdOf(TimeEntry entry) =>
      projectById[assignmentById[entry.assignmentId]?.projectId]?.clientId;

  YearReport report(int year, {DateTime? asOf}) => YearReport.compute(
    year: year,
    today: asOf ?? now,
    entries: entries,
    assignments: assignments,
    projects: projects,
    clients: clients,
    leaveDays: year == now.year ? leaveThisYear : leaveLastYear,
    holidays: holidays.where((d) => d.year == year).toSet(),
    settings: settings,
  );

  late final thisYear = report(now.year);
  late final lastYear = report(now.year - 1);
}

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  bool _exporting = false;

  Future<void> _export(List<TimeEntry> entries) async {
    final messenger = ScaffoldMessenger.of(context);
    final year = DateTime.now().year;
    setState(() => _exporting = true);
    try {
      final csv = entriesCsv(
        year: year,
        entries: entries,
        assignments: ref.read(assignmentsProvider).valueOrNull ?? const [],
        projects: ref.read(projectsProvider).valueOrNull ?? const [],
        clients: ref.read(workClientsProvider).valueOrNull ?? const [],
      );
      final saved = await ref.read(reportFileSaverProvider)(
        'tempo-time-entries-$year.csv',
        Uint8List.fromList(utf8.encode('﻿$csv')),
      );
      if (saved) {
        messenger.showSnackBar(
          SnackBar(content: Text('Exported time entries for $year.')),
        );
      }
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $error')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(timeEntriesProvider);
    final data = _Data(ref, DateTime.now());
    final name = ref
        .watch(authStateProvider)
        .valueOrNull
        ?.displayName
        ?.trim()
        .split(RegExp(r'\s+'))
        .first;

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
                _Header(
                  name: name == null || name.isEmpty ? null : name,
                  hour: data.now.hour,
                  exporting: _exporting,
                  onExport: entriesAsync.hasValue
                      ? () => _export(data.entries)
                      : null,
                ),
                const SizedBox(height: 20),
                if (entriesAsync.isLoading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (entriesAsync.hasError)
                  _Card(
                    child: Text(
                      'Could not load time entries: ${entriesAsync.error}',
                      style: const TextStyle(color: _muted),
                    ),
                  )
                else ...[
                  _StatTiles(data: data),
                  const SizedBox(height: 16),
                  const _TimesheetCard(),
                  const _BudgetsCard(),
                  _TwoColumns(
                    left: _WeekCard(data: data),
                    right: (stretched) =>
                        _TodayCard(data: data, stretched: stretched),
                  ),
                  const SizedBox(height: 16),
                  _TwoColumns(
                    left: _HoursOverviewCard(data: data),
                    right: (_) => _DistributionCard(data: data),
                  ),
                  const SizedBox(height: 16),
                  _RecentEntries(data: data),
                  const SizedBox(height: 16),
                  const _TemplatesBanner(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.hour,
    required this.exporting,
    required this.onExport,
  });

  final String? name;
  final int hour;
  final bool exporting;
  final VoidCallback? onExport;

  @override
  Widget build(BuildContext context) {
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 18
        ? 'Good afternoon'
        : 'Good evening';
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'WORKSPACE  /  DASHBOARD',
          style: TextStyle(
            fontSize: 10,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
            color: _subtle,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          name == null ? greeting : '$greeting, $name',
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.7,
            color: _ink,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Here’s your work at a glance. Let’s make today count.',
          style: TextStyle(fontSize: 13, color: _muted),
        ),
      ],
    );
    final export = OutlinedButton.icon(
      onPressed: exporting ? null : onExport,
      style: OutlinedButton.styleFrom(
        foregroundColor: _ink,
        backgroundColor: Colors.white,
        side: const BorderSide(color: _border),
        minimumSize: const Size(0, 38),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: const Icon(Icons.file_download_outlined, size: 17),
      label: const Text(
        'Export',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 560
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [title, const SizedBox(height: 14), export],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: title),
                export,
              ],
            ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );
}

class _CardTitle extends StatelessWidget {
  const _CardTitle({required this.title, required this.subtitle, this.action});

  final String title;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(subtitle, style: const TextStyle(fontSize: 11, color: _muted)),
          ],
        ),
      ),
      ?action,
    ],
  );
}

class _TwoColumns extends StatelessWidget {
  const _TwoColumns({required this.left, required this.right});

  final Widget left;

  /// Built with `stretched: true` when it sits beside [left] at equal
  /// height (so it may use flexible space), false when stacked.
  final Widget Function(bool stretched) right;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 860) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [left, const SizedBox(height: 16), right(false)],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 7, child: left),
            const SizedBox(width: 16),
            Expanded(flex: 4, child: right(true)),
          ],
        ),
      );
    },
  );
}

/// Neutral change chip: more hours isn't necessarily good, so no green/red.
class _DeltaChip extends StatelessWidget {
  const _DeltaChip(this.change);

  final double change;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xFFF2F3F6),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          change >= 0 ? Icons.north_east : Icons.south_east,
          size: 11,
          color: _muted,
        ),
        const SizedBox(width: 3),
        Text(
          '${(change.abs() * 100).toStringAsFixed(1)}%',
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: _muted,
          ),
        ),
      ],
    ),
  );
}

class _StatTiles extends ConsumerWidget {
  const _StatTiles({required this.data});

  final _Data data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = data.now;
    final (month, previousMonth) = monthToDate(data.entries, now);
    final expectedMonth = data.settings.expectedHoursInMonth(
      now,
      holidays: data.holidays,
    );
    final year = data.thisYear;
    final activeClients = {
      for (final entry in data.entries)
        if (entry.startedAt.year == now.year &&
            workEntryTypes.contains(entry.type))
          data.clientIdOf(entry),
    }.whereType<String>().length;
    final overtime = year.overtimeHours;
    final endOfLastMonth = DateTime(now.year, now.month, 0, 12);
    final overtimeLastMonth = now.month == 1
        ? null
        : data.report(now.year, asOf: endOfLastMonth).overtimeHours;
    final balance = ref.watch(currentVacationBalanceProvider);

    final tiles = [
      _StatTile(
        icon: Icons.schedule,
        tint: const Color(0xFFF0EEFF),
        iconColor: _purple,
        label: 'Hours this month',
        value: _h(month),
        unit: 'h',
        foot: 'of ${_h(expectedMonth, decimals: 0)}h expected',
        change: previousMonth > 0
            ? (month - previousMonth) / previousMonth
            : null,
      ),
      _StatTile(
        icon: Icons.show_chart,
        tint: const Color(0xFFEEF3FE),
        iconColor: const Color(0xFF4C6FD8),
        label: 'Hours this year',
        value: NumberFormat.decimalPattern().format(year.totalHours.round()),
        unit: 'h',
        foot:
            'Across $activeClients active client'
            '${activeClients == 1 ? '' : 's'}',
        change: year.changeFromPreviousPeriod,
      ),
      _StatTile(
        icon: Icons.bolt_outlined,
        tint: const Color(0xFFFFF4E8),
        iconColor: _warning,
        label: 'Overtime balance',
        value: _signed(overtime),
        unit: 'h',
        foot: overtimeLastMonth == null
            ? 'Since 1 January'
            : '${overtime >= overtimeLastMonth ? 'Up' : 'Down'} '
                  '${_h((overtime - overtimeLastMonth).abs())}h since last '
                  'month',
      ),
      _StatTile(
        icon: Icons.calendar_month_outlined,
        tint: const Color(0xFFEAF6EF),
        iconColor: const Color(0xFF2E8A5A),
        label: 'Vacation remaining',
        value: balance == null ? '—' : _h(balance.remaining),
        unit: balance == null ? null : 'h',
        foot: balance == null
            ? 'Set up your leave allowance'
            : '${_h(balance.used)}h used'
                  '${balance.planned > 0 ? ' · ${_h(balance.planned)}h planned' : ''}',
        onTap: () => context.go('/leave'),
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 960
            ? 4
            : constraints.maxWidth >= 340
            ? 2
            : 1;
        const gap = 16.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final tile in tiles) SizedBox(width: width, child: tile),
          ],
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.tint,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.foot,
    this.unit,
    this.change,
    this.onTap,
  });

  final IconData icon;
  final Color tint;
  final Color iconColor;
  final String label;
  final String value;
  final String? unit;
  final String foot;
  final double? change;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: _border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: tint,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 17, color: iconColor),
                ),
                const Spacer(),
                if (change != null) _DeltaChip(change!),
              ],
            ),
            const SizedBox(height: 16),
            Text(label, style: const TextStyle(fontSize: 11, color: _muted)),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: value),
                  if (unit != null)
                    TextSpan(
                      text: ' $unit',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: _muted,
                      ),
                    ),
                ],
              ),
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              foot,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: _subtle),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Whether the month's timesheet is generated and still matches the hours.
/// Hidden while loading.
class _TimesheetCard extends ConsumerWidget {
  const _TimesheetCard();

  static String _count(int n, String one, String many) =>
      '$n ${n == 1 ? one : many}';

  Future<void> _generate(BuildContext context, DateTime month) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showGenerateTimesheetDialog(context, month: month);
    if (result == null) return;
    messenger.showSnackBar(
      SnackBar(content: Text('Generated ${result.file.fileName}.')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(dashboardTimesheetStatusProvider);
    if (status == null) return const SizedBox.shrink();
    final monthName = DateFormat.yMMMM().format(status.month);
    final now = DateTime.now();
    final pastMonth = status.month.isBefore(DateTime(now.year, now.month));
    final generatedAt = status.timesheet == null
        ? null
        : DateFormat('d MMM, HH:mm').format(status.timesheet!.createdAt);

    final (label, color) = switch (status.state) {
      TimesheetState.notGenerated => (
        'Not generated',
        pastMonth ? _warning : _muted,
      ),
      TimesheetState.upToDate => ('Up to date', const Color(0xFF2E8A5A)),
      TimesheetState.outOfDate => ('Out of date', _warning),
    };
    final changes = [
      if (status.changedEntries > 0)
        '${_count(status.changedEntries, 'entry', 'entries')} added or changed',
      if (status.removedEntries > 0)
        '${_count(status.removedEntries, 'entry', 'entries')} removed',
      if (status.changedLeaveDays > 0)
        '${_count(status.changedLeaveDays, 'leave day', 'leave days')} '
            'booked or changed',
    ];
    final detail = switch (status.state) {
      TimesheetState.notGenerated =>
        pastMonth
            ? '${DateFormat.MMMM().format(status.month)} is over. Generate '
                  'its timesheet.'
            : '${_h(status.loggedHours)}h logged so far. Generate it once the '
                  'month\'s hours are in.',
      TimesheetState.upToDate =>
        'Generated $generatedAt and still matches your hours.',
      TimesheetState.outOfDate =>
        'Generated $generatedAt. Since then: ${changes.join(', ')}.',
    };

    final canGenerate = ref.watch(timesheetGenerationAvailableProvider);
    final route =
        '/timesheets?month=${DateFormat('yyyy-MM').format(status.month)}';
    final Widget action = canGenerate && status.state != TimesheetState.upToDate
        ? FilledButton.icon(
            onPressed: () => _generate(context, status.month),
            icon: const Icon(Icons.description_outlined, size: 17),
            label: Text(
              status.state == TimesheetState.outOfDate
                  ? 'Generate again'
                  : 'Generate',
            ),
          )
        : OutlinedButton(
            onPressed: () => context.go(route),
            style: OutlinedButton.styleFrom(
              foregroundColor: _ink,
              side: const BorderSide(color: _border),
            ),
            child: const Text('Open timesheets'),
          );

    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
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
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Timesheet · $monthName',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            chip,
          ],
        ),
        const SizedBox(height: 4),
        Text(detail, style: const TextStyle(fontSize: 11, color: _muted)),
      ],
    );
    final icon = Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: const Color(0xFFF0EEFF),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(Icons.description_outlined, size: 17, color: _purple),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: _Card(
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 560) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      icon,
                      const SizedBox(width: 12),
                      Expanded(child: text),
                    ],
                  ),
                  const SizedBox(height: 14),
                  action,
                ],
              );
            }
            return Row(
              children: [
                icon,
                const SizedBox(width: 12),
                Expanded(child: text),
                const SizedBox(width: 16),
                action,
              ],
            );
          },
        ),
      ),
    );
  }
}

/// This year's budgets: what's left (red when over) or, without a limit,
/// what was spent; and how many expenses wait to be emailed. Hidden while
/// loading and when there are no budgets.
class _BudgetsCard extends ConsumerWidget {
  const _BudgetsCard();

  static const _danger = Color(0xFFCE5252);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final year = DateTime.now().year;
    final budgets = ref.watch(budgetsProvider).valueOrNull;
    final expenses = ref.watch(expensesProvider(year)).valueOrNull;
    if (budgets == null || expenses == null) return const SizedBox.shrink();
    final balances = [
      for (final budget in budgets)
        if (!budget.isArchived)
          BudgetBalance.compute(budget: budget, year: year, expenses: expenses),
    ];
    if (balances.isEmpty) return const SizedBox.shrink();
    final notSent = balances.fold(0, (sum, b) => sum + b.notSent);

    Widget row(BudgetBalance balance) {
      final over = balance.isOverBudget;
      final value = !balance.hasLimit
          ? '${formatEuros(balance.spentCents)} spent'
          : over
          ? '${formatEuros(-balance.remainingCents)} over'
          : '${formatEuros(balance.remainingCents)} left';
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    balance.budget.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: _ink),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: over ? _danger : _ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (balance.hasLimit)
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: balance.spentFraction,
                  minHeight: 5,
                  backgroundColor: const Color(0xFFEAEAF2),
                  color: over ? _danger : _purple,
                ),
              )
            else
              const Text(
                'No limit',
                style: TextStyle(fontSize: 10, color: _subtle),
              ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CardTitle(
              title: 'Budgets',
              subtitle: notSent > 0
                  ? '$year · $notSent expense${notSent == 1 ? '' : 's'} '
                        'ready to send'
                  : '$year',
              action: TextButton(
                onPressed: () => context.go('/budgets'),
                child: const Text('View all'),
              ),
            ),
            for (final balance in balances) row(balance),
          ],
        ),
      ),
    );
  }
}

class _MiniDropdown<T> extends StatelessWidget {
  const _MiniDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    height: 32,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(8),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        isDense: true,
        icon: const Icon(Icons.expand_more, size: 16, color: _muted),
        style: const TextStyle(fontSize: 11, color: _ink),
        items: [
          for (final entry in items.entries)
            DropdownMenuItem(value: entry.key, child: Text(entry.value)),
        ],
        onChanged: (value) {
          if (value != null) onChanged(value);
        },
      ),
    ),
  );
}

class _WeekCard extends StatefulWidget {
  const _WeekCard({required this.data});

  final _Data data;

  @override
  State<_WeekCard> createState() => _WeekCardState();
}

class _WeekCardState extends State<_WeekCard> {
  bool _lastWeek = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final thisMonday = weekStart(data.now);
    final monday = _lastWeek
        ? DateTime(thisMonday.year, thisMonday.month, thisMonday.day - 7)
        : thisMonday;
    final previousMonday = DateTime(monday.year, monday.month, monday.day - 7);
    final days = hoursByDay(data.entries, monday);
    final total = days.fold<double>(0, (s, h) => s + h);
    final previous = hoursByDay(
      data.entries,
      previousMonday,
    ).fold<double>(0, (s, h) => s + h);
    final expected = [
      for (var i = 0; i < 7; i++)
        () {
          final day = DateTime(monday.year, monday.month, monday.day + i);
          return data.settings.isWorkingDay(day) && !data.holidays.contains(day)
              ? data.settings.hoursPerDay
              : 0.0;
        }(),
    ];
    final peak = [...days, ...expected].fold<double>(0, math.max);
    final step = peak <= 8 ? 4.0 : (peak / 3).ceilToDouble();
    final maxY = math.max(step * 2, (peak / step).ceil() * step);
    const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle(
            title: _lastWeek ? 'Last week' : 'This week',
            subtitle: 'Your registered hours, by day',
            action: _MiniDropdown<bool>(
              value: _lastWeek,
              items: const {false: 'This week', true: 'Last week'},
              onChanged: (value) => setState(() => _lastWeek = value),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: _h(total)),
                    const TextSpan(
                      text: ' h',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: _muted,
                      ),
                    ),
                  ],
                ),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              if (previous > 0) _DeltaChip((total - previous) / previous),
              Text(
                'vs ${_h(previous)}h the week before',
                style: const TextStyle(fontSize: 10, color: _subtle),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 170,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final slot = (constraints.maxWidth - 32) / 7;
                final barWidth = (slot * 0.4).clamp(6.0, 24.0);
                return BarChart(
                  BarChartData(
                    maxY: maxY,
                    alignment: BarChartAlignment.spaceAround,
                    borderData: FlBorderData(
                      show: true,
                      border: const Border(bottom: BorderSide(color: _border)),
                    ),
                    gridData: FlGridData(
                      drawVerticalLine: false,
                      horizontalInterval: step,
                      getDrawingHorizontalLine: (_) =>
                          const FlLine(color: ChartColors.grid, strokeWidth: 1),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          interval: step,
                          getTitlesWidget: (value, meta) => SideTitleWidget(
                            meta: meta,
                            child: Text(
                              _h(value, decimals: 0),
                              style: const TextStyle(
                                fontSize: 10,
                                color: _subtle,
                              ),
                            ),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 24,
                          getTitlesWidget: (value, meta) => SideTitleWidget(
                            meta: meta,
                            child: Text(
                              labels[value.toInt()],
                              style: const TextStyle(
                                fontSize: 11,
                                color: _muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    barTouchData: BarTouchData(
                      allowTouchBarBackDraw: true,
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => _ink,
                        tooltipBorderRadius: BorderRadius.circular(8),
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipItem: (group, _, _, _) {
                          final day = DateTime(
                            monday.year,
                            monday.month,
                            monday.day + group.x,
                          );
                          return BarTooltipItem(
                            '${_h(days[group.x])}h\n',
                            const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                            children: [
                              TextSpan(
                                text:
                                    '${DateFormat('EEE d MMM').format(day)}'
                                    '${expected[group.x] > 0 ? ' · ${_h(expected[group.x])}h expected' : ''}',
                                style: const TextStyle(
                                  color: Color(0xFFC9CCD6),
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < 7; i++)
                        BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: days[i],
                              width: barWidth,
                              color: ChartColors.logged,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                              backDrawRodData: BackgroundBarChartRodData(
                                show: expected[i] > 0,
                                toY: expected[i],
                                color: ChartColors.expectedTrack,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          const Wrap(
            spacing: 16,
            children: [
              _Legend(color: ChartColors.logged, label: 'Logged'),
              _Legend(color: ChartColors.expectedTrack, label: 'Expected'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label, this.line = false});

  final Color color;
  final String label;

  /// Line key instead of a swatch, for line series.
  final bool line;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: line ? 14 : 9,
        height: line ? 2 : 9,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontSize: 10, color: _muted)),
    ],
  );
}

class _TodayCard extends ConsumerWidget {
  const _TodayCard({required this.data, required this.stretched});

  final _Data data;
  final bool stretched;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = data.now;
    final today = DateTime(now.year, now.month, now.day);
    final todays =
        data.entries
            .where(
              (e) =>
                  !e.startedAt.isBefore(today) &&
                  e.startedAt.isBefore(today.add(const Duration(days: 1))),
            )
            .toList()
          ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    final logged = todays.fold<double>(
      0,
      (s, e) => s + e.duration.inMinutes / 60,
    );
    final holiday = data.holidays.contains(today);
    final workday = data.settings.isWorkingDay(today) && !holiday;
    final templates =
        ref.watch(templatesProvider).valueOrNull ?? const <TimeEntryTemplate>[];
    final defaultId = ref
        .watch(weekdayDefaultsProvider)
        .valueOrNull?[today.weekday];
    final template = templates
        .where((t) => t.id == defaultId)
        .cast<TimeEntryTemplate?>()
        .firstOrNull;

    Widget chip(String label, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle(
            title: 'Today’s overview',
            subtitle: DateFormat('EEEE, MMMM d').format(now),
            action: logged > 0
                ? chip('On track', const Color(0xFF2E8A5A))
                : holiday
                ? chip('Public holiday', _muted)
                : workday
                ? chip('Needs attention', _warning)
                : null,
          ),
          const SizedBox(height: 20),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: _h(logged)),
                const TextSpan(
                  text: '  hours logged',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    color: _muted,
                  ),
                ),
              ],
            ),
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 16),
          if (todays.isEmpty) ...[
            Text(
              workday ? 'No hours registered yet' : 'Nothing logged today',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              template == null
                  ? 'Get your day started with a quick entry.'
                  : 'Uses your “${template.name}” template for '
                        '${DateFormat('EEEE').format(now)}.',
              style: const TextStyle(fontSize: 11, color: _muted),
            ),
          ] else
            for (final entry in todays.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: _purple,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        data.assignmentById[entry.assignmentId]?.name ??
                            'Unknown assignment',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: _ink),
                      ),
                    ),
                    Text(
                      entry.isRunning
                          ? 'Running'
                          : '${_h(entry.duration.inMinutes / 60)}h',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                  ],
                ),
              ),
          if (stretched) const Spacer(),
          const SizedBox(height: 16),
          todays.isEmpty
              ? FilledButton.icon(
                  onPressed: () => template == null
                      ? context.go('/time-tracking')
                      : applyTemplateToday(context, ref, template),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Register today’s hours'),
                )
              : OutlinedButton.icon(
                  onPressed: () => context.go('/time-tracking'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _ink,
                    side: const BorderSide(color: _border),
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add more time'),
                ),
        ],
      ),
    );
  }
}

class _HoursOverviewCard extends StatefulWidget {
  const _HoursOverviewCard({required this.data});

  final _Data data;

  @override
  State<_HoursOverviewCard> createState() => _HoursOverviewCardState();
}

class _HoursOverviewCardState extends State<_HoursOverviewCard> {
  bool _wholeYear = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final now = data.now;
    final allMonths = [...data.lastYear.months, ...data.thisYear.months];
    final currentIndex = 12 + now.month - 1;
    final months = _wholeYear
        ? data.thisYear.months.sublist(0, now.month)
        : allMonths.sublist(currentIndex - 5, currentIndex + 1);
    final peak = months.fold<double>(
      0,
      (m, r) => math.max(m, math.max(r.totalHours, r.expectedHours)),
    );
    final step = peak <= 0 ? 40.0 : ((peak / 3) / 20).ceil() * 20.0;
    final maxY = math.max(step, (peak / step).ceil() * step);

    LineChartBarData line(
      List<double> values,
      Color color, {
      bool area = false,
      bool dashed = false,
    }) => LineChartBarData(
      spots: [
        for (var i = 0; i < values.length; i++) FlSpot(i.toDouble(), values[i]),
      ],
      isCurved: true,
      preventCurveOverShooting: true,
      color: color,
      barWidth: 2,
      isStrokeCapRound: true,
      dashArray: dashed ? [6, 4] : null,
      dotData: const FlDotData(show: false),
      belowBarData: BarAreaData(
        show: area,
        color: color.withValues(alpha: 0.1),
      ),
    );

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle(
            title: 'Hours overview',
            subtitle: 'Actual hours vs your monthly target',
            action: _MiniDropdown<bool>(
              value: _wholeYear,
              items: const {false: 'Last 6 months', true: 'This year'},
              onChanged: (value) => setState(() => _wholeYear = value),
            ),
          ),
          const SizedBox(height: 14),
          const Wrap(
            spacing: 16,
            children: [
              _Legend(
                color: ChartColors.logged,
                label: 'Actual hours',
                line: true,
              ),
              _Legend(
                color: ChartColors.expectedLine,
                label: 'Expected hours',
                line: true,
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 190,
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: maxY,
                minX: 0,
                maxX: (months.length - 1).toDouble(),
                borderData: FlBorderData(
                  show: true,
                  border: const Border(bottom: BorderSide(color: _border)),
                ),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: step,
                  getDrawingHorizontalLine: (_) =>
                      const FlLine(color: ChartColors.grid, strokeWidth: 1),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 34,
                      interval: step,
                      getTitlesWidget: (value, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(
                          _h(value, decimals: 0),
                          style: const TextStyle(fontSize: 10, color: _subtle),
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 1,
                      reservedSize: 24,
                      getTitlesWidget: (value, meta) {
                        if (value != value.roundToDouble()) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(
                            DateFormat.MMM().format(
                              months[value.toInt()].month,
                            ),
                            style: const TextStyle(fontSize: 11, color: _muted),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  getTouchedSpotIndicator: (bar, indexes) => [
                    for (final _ in indexes)
                      const TouchedSpotIndicatorData(
                        FlLine(color: _subtle, strokeWidth: 1),
                        FlDotData(show: true),
                      ),
                  ],
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => _ink,
                    tooltipBorderRadius: BorderRadius.circular(8),
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipItems: (spots) => [
                      for (final spot in spots)
                        LineTooltipItem(
                          spot.barIndex == 0
                              ? '${DateFormat.yMMM().format(months[spot.x.toInt()].month)}\n'
                                    '${_h(spot.y)}h actual'
                              : '${_h(spot.y)}h expected',
                          TextStyle(
                            color: spot.barIndex == 0
                                ? Colors.white
                                : const Color(0xFFC9CCD6),
                            fontSize: 11,
                            fontWeight: spot.barIndex == 0
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                    ],
                  ),
                ),
                lineBarsData: [
                  line(
                    [for (final m in months) m.totalHours],
                    ChartColors.logged,
                    area: true,
                  ),
                  line(
                    [for (final m in months) m.expectedHours],
                    ChartColors.expectedLine,
                    dashed: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => context.go('/reports'),
              child: const Text('Open reports'),
            ),
          ),
        ],
      ),
    );
  }
}

class _DistributionCard extends StatefulWidget {
  const _DistributionCard({required this.data});

  final _Data data;

  @override
  State<_DistributionCard> createState() => _DistributionCardState();
}

class _DistributionCardState extends State<_DistributionCard> {
  bool _byAssignment = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final now = data.now;
    final slices = distribution(
      data.entries.where((e) => workEntryTypes.contains(e.type)),
      keyOf: (e) => _byAssignment ? e.assignmentId : (data.clientIdOf(e) ?? ''),
      from: DateTime(now.year, now.month),
      until: DateTime(now.year, now.month + 1),
    );
    final total = slices.fold<double>(0, (s, slice) => s + slice.$2);
    // Colors follow the entity: slots by id order among the shown slices.
    final ids = [for (final (key, _) in slices) ?key]..sort();
    Color colorOf(String? key) => key == null
        ? ChartColors.other
        : ChartColors.categorical[ids.indexOf(key) %
              ChartColors.categorical.length];
    String labelOf(String? key) {
      if (key == null) return 'Other';
      if (_byAssignment) {
        return data.assignmentById[key]?.name ?? 'Deleted assignment';
      }
      return data.clientById[key]?.name ?? 'No client';
    }

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CardTitle(
            title: 'Time distribution',
            subtitle: 'Where your work hours go this month',
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('By client')),
                ButtonSegment(value: true, label: Text('By assignment')),
              ],
              selected: {_byAssignment},
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 11)),
              ),
              onSelectionChanged: (value) =>
                  setState(() => _byAssignment = value.first),
            ),
          ),
          const SizedBox(height: 16),
          if (slices.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 30),
              child: Text(
                'No work hours logged this month yet.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: _muted),
              ),
            )
          else
            Row(
              children: [
                SizedBox(
                  width: 130,
                  height: 130,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      PieChart(
                        PieChartData(
                          startDegreeOffset: -90,
                          sectionsSpace: 2,
                          centerSpaceRadius: 44,
                          sections: [
                            for (final (key, hours) in slices)
                              PieChartSectionData(
                                value: hours,
                                color: colorOf(key),
                                radius: 18,
                                showTitle: false,
                              ),
                          ],
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _h(total, decimals: 0),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                          const Text(
                            'hours',
                            style: TextStyle(fontSize: 10, color: _muted),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    children: [
                      for (final (key, hours) in slices)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: colorOf(key),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  labelOf(key),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _ink,
                                  ),
                                ),
                              ),
                              Text(
                                '${_h(hours, decimals: 0)}h · '
                                '${(hours / total * 100).round()}%',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _RecentEntries extends ConsumerWidget {
  const _RecentEntries({required this.data});

  final _Data data;

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    TimeEntry entry,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete entry?'),
        content: Text(
          '${DateFormat.yMMMEd().format(entry.startedAt)} · '
          '${_h(entry.duration.inMinutes / 60)}h '
          '${entry.type.label.toLowerCase()}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFCE5252),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(timeEntryRepositoryProvider).deleteTimeEntry(entry.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = [...data.entries]
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final rows = recent.take(5).toList();
    const header = TextStyle(
      fontSize: 9,
      letterSpacing: 1,
      fontWeight: FontWeight.w700,
      color: _subtle,
    );
    const flex = [2, 4, 3, 5, 3, 2];
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle(
            title: 'Recent time entries',
            subtitle: 'Your latest registered work',
            action: TextButton(
              onPressed: () => context.go('/timesheets'),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('View all', style: TextStyle(fontSize: 11)),
                  Icon(Icons.chevron_right, size: 16),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'No time entries yet.',
                style: TextStyle(fontSize: 12, color: _muted),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 720;
                return Column(
                  children: [
                    if (wide)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 10,
                        ),
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: _border)),
                        ),
                        child: Row(
                          children: [
                            for (final (i, label) in const [
                              'DATE',
                              'ASSIGNMENT',
                              'CLIENT',
                              'DESCRIPTION',
                              'TYPE',
                              'HOURS',
                            ].indexed)
                              Expanded(
                                flex: flex[i],
                                child: Text(
                                  label,
                                  textAlign: i == 5
                                      ? TextAlign.right
                                      : TextAlign.left,
                                  style: header,
                                ),
                              ),
                            const SizedBox(width: 84),
                          ],
                        ),
                      ),
                    for (final entry in rows)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: _border)),
                        ),
                        child: Row(
                          children: [
                            if (wide) ...[
                              Expanded(
                                flex: flex[0],
                                child: Text(
                                  DateFormat.MMMd().format(entry.startedAt),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: flex[1],
                                child: Text(
                                  data
                                          .assignmentById[entry.assignmentId]
                                          ?.name ??
                                      'Unknown assignment',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: flex[2],
                                child: Text(
                                  data
                                          .clientById[data.clientIdOf(entry)]
                                          ?.name ??
                                      '—',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _muted,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: flex[3],
                                child: Text(
                                  entry.description ?? '—',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _muted,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: flex[4],
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: _TypeTag(entry.type),
                                ),
                              ),
                            ] else
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${DateFormat.MMMd().format(entry.startedAt)} · '
                                        '${data.assignmentById[entry.assignmentId]?.name ?? 'Unknown assignment'}',
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: _ink,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      _TypeTag(entry.type),
                                    ],
                                  ),
                                ),
                              ),
                            Expanded(
                              flex: wide ? flex[5] : 0,
                              child: Text(
                                entry.isRunning
                                    ? 'Running'
                                    : '${_h(entry.duration.inMinutes / 60)}h',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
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
                                    onPressed: entry.isRunning
                                        ? null
                                        : () => showTimeEntryDialog(
                                            context,
                                            ref,
                                            entry: entry,
                                          ),
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 16,
                                      color: _subtle,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete entry',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: entry.isRunning
                                        ? null
                                        : () => _delete(context, ref, entry),
                                    icon: const Icon(
                                      Icons.close,
                                      size: 16,
                                      color: _subtle,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _TypeTag extends StatelessWidget {
  const _TypeTag(this.type);

  final TimeEntryType type;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: const Color(0xFFF2F3F6),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      type.label,
      style: const TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w600,
        color: _muted,
      ),
    ),
  );
}

class _TemplatesBanner extends StatelessWidget {
  const _TemplatesBanner();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    decoration: BoxDecoration(
      color: const Color(0xFFFAF9FF),
      border: Border.all(color: const Color(0xFFE9E7F5)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: const Color(0xFFF0EEFF),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(
            Icons.auto_awesome_outlined,
            size: 17,
            color: _purple,
          ),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Make time tracking effortless',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              SizedBox(height: 3),
              Text(
                'Set up templates for your most common workdays and register '
                'hours in seconds.',
                style: TextStyle(fontSize: 11, color: _muted),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: () => context.go('/templates'),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Explore templates', style: TextStyle(fontSize: 11)),
              Icon(Icons.chevron_right, size: 16),
            ],
          ),
        ),
      ],
    ),
  );
}
