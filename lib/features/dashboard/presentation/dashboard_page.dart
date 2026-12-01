import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../time_tracking/application/time_tracking_providers.dart';
import '../../time_tracking/domain/time_entry.dart';
import '../../work/application/work_providers.dart';
import '../../work/domain/assignment.dart';
import '../../work/domain/project.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entriesAsync = ref.watch(timeEntriesProvider);
    final assignmentsAsync = ref.watch(assignmentsProvider);
    final projectsAsync = ref.watch(projectsProvider);

    if (entriesAsync.isLoading ||
        assignmentsAsync.isLoading ||
        projectsAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final error =
        entriesAsync.error ?? assignmentsAsync.error ?? projectsAsync.error;
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                color: Color(0xFFD66B6B),
                size: 32,
              ),
              const SizedBox(height: 12),
              const Text('Could not load your dashboard data.'),
              const SizedBox(height: 8),
              Text(
                error.toString(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: Color(0xFF858A9B)),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () {
                  ref.invalidate(timeEntriesProvider);
                  ref.invalidate(assignmentsProvider);
                  ref.invalidate(projectsProvider);
                },
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    final entries = entriesAsync.value ?? const <TimeEntry>[];
    final assignments = assignmentsAsync.value ?? const <Assignment>[];
    final projects = projectsAsync.value ?? const <Project>[];
    final hasRunningEntry = entries.any((entry) => entry.isRunning);

    if (hasRunningEntry) {
      return StreamBuilder<int>(
        stream: Stream<int>.periodic(
          const Duration(seconds: 1),
          (tick) => tick,
        ),
        builder: (context, _) => _DashboardContent(
          entries: entries,
          assignments: assignments,
          projects: projects,
          now: DateTime.now(),
        ),
      );
    }

    return _DashboardContent(
      entries: entries,
      assignments: assignments,
      projects: projects,
      now: DateTime.now(),
    );
  }
}

class _DashboardContent extends StatelessWidget {
  const _DashboardContent({
    required this.entries,
    required this.assignments,
    required this.projects,
    required this.now,
  });

  final List<TimeEntry> entries;
  final List<Assignment> assignments;
  final List<Project> projects;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final assignmentById = {for (final item in assignments) item.id: item};
    final projectById = {for (final item in projects) item.id: item};
    final weekStart = _startOfWeek(now);
    final monthStart = DateTime(now.year, now.month);
    final nextMonth = DateTime(now.year, now.month + 1);
    final yearStart = DateTime(now.year);
    final weeklyEntries = entries.where(
      (entry) =>
          !entry.startedAt.isBefore(weekStart) &&
          entry.startedAt.isBefore(weekStart.add(const Duration(days: 7))),
    );
    final monthlyEntries = entries.where(
      (entry) =>
          !entry.startedAt.isBefore(monthStart) &&
          entry.startedAt.isBefore(nextMonth),
    );
    final yearlyEntries = entries.where(
      (entry) =>
          !entry.startedAt.isBefore(yearStart) &&
          entry.startedAt.isBefore(DateTime(now.year + 1)),
    );

    final weekTotal = _totalDuration(weeklyEntries, now);
    final monthTotal = _totalDuration(monthlyEntries, now);
    final yearTotal = _totalDuration(yearlyEntries, now);
    final todayEntries =
        entries.where((entry) => _sameDay(entry.startedAt, now)).toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final todayTotal = _totalDuration(todayEntries, now);
    final billableTotal = _totalDuration(
      monthlyEntries.where(
        (entry) => assignmentById[entry.assignmentId]?.isBillable ?? false,
      ),
      now,
    );
    final nonBillableTotal = monthTotal - billableTotal;
    final weekDurations = List<Duration>.generate(7, (index) {
      final day = weekStart.add(Duration(days: index));
      return _totalDuration(
        weeklyEntries.where((entry) => _sameDay(entry.startedAt, day)),
        now,
      );
    });

    final projectDurations = <String, Duration>{};
    for (final entry in monthlyEntries) {
      final assignment = assignmentById[entry.assignmentId];
      final project = assignment == null
          ? null
          : projectById[assignment.projectId];
      final label = project?.name ?? 'Other / archived';
      projectDurations.update(
        label,
        (duration) => duration + entry.durationAt(now),
        ifAbsent: () => entry.durationAt(now),
      );
    }
    final distribution = projectDurations.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return ColoredBox(
      color: const Color(0xFFF7F8FC),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(32, 30, 32, 40),
        children: [
          const _Breadcrumb(label: 'DASHBOARD'),
          const SizedBox(height: 18),
          Text(
            'Welcome back',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: const Color(0xFF20222D),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Here’s your work at a glance. Let’s make today count.',
            style: TextStyle(fontSize: 13, color: Color(0xFF858A9B)),
          ),
          const SizedBox(height: 26),
          LayoutBuilder(
            builder: (context, constraints) {
              final count = constraints.maxWidth > 1000
                  ? 4
                  : constraints.maxWidth > 620
                  ? 2
                  : 1;
              return GridView.count(
                crossAxisCount: count,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: count == 4 ? 1.75 : 2.4,
                children: [
                  _MetricCard(
                    icon: Icons.schedule,
                    title: 'Hours this month',
                    value: _formatHours(monthTotal),
                    foot: '${monthlyEntries.length} time entries',
                    tint: const Color(0xFFEFEDFF),
                    accent: const Color(0xFF6254E8),
                  ),
                  _MetricCard(
                    icon: Icons.monitor_heart_outlined,
                    title: 'Hours this year',
                    value: _formatHours(yearTotal),
                    foot: 'Since 1 January ${now.year}',
                    tint: const Color(0xFFEAF1FF),
                    accent: const Color(0xFF5682D9),
                  ),
                  const _MetricCard(
                    icon: Icons.bolt,
                    title: 'Overtime balance',
                    value: '—',
                    foot: 'Set your work schedule',
                    tint: Color(0xFFFFF3E7),
                    accent: Color(0xFFD9943F),
                  ),
                  const _MetricCard(
                    icon: Icons.calendar_month,
                    title: 'Vacation remaining',
                    value: '—',
                    foot: 'Configure your allowance',
                    tint: Color(0xFFEAF6EF),
                    accent: Color(0xFF58A47A),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 900;
              final week = _Panel(
                child: _WeekChart(
                  weekStart: weekStart,
                  durations: weekDurations,
                  total: weekTotal,
                ),
              );
              final today = _Panel(
                child: _TodayPanel(
                  date: now,
                  total: todayTotal,
                  entries: todayEntries,
                  assignmentById: assignmentById,
                ),
              );
              if (stacked) {
                return Column(
                  children: [week, const SizedBox(height: 16), today],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 7, child: week),
                  const SizedBox(width: 16),
                  Expanded(flex: 4, child: today),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 900;
              final hours = _Panel(
                child: _HoursPanel(
                  total: monthTotal,
                  billable: billableTotal,
                  nonBillable: nonBillableTotal,
                ),
              );
              final distributionPanel = _Panel(
                child: _DistributionPanel(items: distribution),
              );
              if (stacked) {
                return Column(
                  children: [
                    hours,
                    const SizedBox(height: 16),
                    distributionPanel,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 7, child: hours),
                  const SizedBox(width: 16),
                  Expanded(flex: 4, child: distributionPanel),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Text(
        'WORKSPACE',
        style: TextStyle(
          fontSize: 9,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: Color(0xFFA0A4B1),
        ),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 10),
        child: Text('/', style: TextStyle(color: Color(0xFFB7BBC5))),
      ),
      Text(
        label,
        style: const TextStyle(
          fontSize: 9,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: Color(0xFFA0A4B1),
        ),
      ),
    ],
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.foot,
    required this.tint,
    required this.accent,
  });

  final IconData icon;
  final String title;
  final String value;
  final String foot;
  final Color tint;
  final Color accent;

  @override
  Widget build(BuildContext context) => _Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: tint,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, color: accent, size: 18),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          style: const TextStyle(fontSize: 11, color: Color(0xFF858A9B)),
        ),
        const SizedBox(height: 5),
        Text(
          value,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: Color(0xFF20222D),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          foot,
          style: const TextStyle(fontSize: 10, color: Color(0xFFA0A4B1)),
        ),
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: const Color(0xFFE6E8EF)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );
}

class _WeekChart extends StatelessWidget {
  const _WeekChart({
    required this.weekStart,
    required this.durations,
    required this.total,
  });

  final DateTime weekStart;
  final List<Duration> durations;
  final Duration total;

  @override
  Widget build(BuildContext context) {
    final maxMinutes = durations.fold<int>(
      0,
      (maximum, duration) =>
          duration.inMinutes > maximum ? duration.inMinutes : maximum,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'This week',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 5),
        const Text(
          'Your registered hours, by day',
          style: TextStyle(fontSize: 10, color: Color(0xFF9A9EAB)),
        ),
        const SizedBox(height: 24),
        Text(
          '${_formatHours(total)} h',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 125,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var index = 0; index < 7; index++)
                Expanded(
                  child: _DayBar(
                    date: weekStart.add(Duration(days: index)),
                    duration: durations[index],
                    maxMinutes: maxMinutes,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DayBar extends StatelessWidget {
  const _DayBar({
    required this.date,
    required this.duration,
    required this.maxMinutes,
  });

  final DateTime date;
  final Duration duration;
  final int maxMinutes;

  @override
  Widget build(BuildContext context) {
    final fraction = maxMinutes == 0 ? 0.0 : duration.inMinutes / maxMinutes;
    final dayLabel = DateFormat('E').format(date);
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(
          duration == Duration.zero ? '' : _formatHours(duration),
          style: const TextStyle(fontSize: 9, color: Color(0xFF858A9B)),
        ),
        const SizedBox(height: 5),
        Container(
          height: (76 * fraction.clamp(0.0, 1.0) + 2).toDouble(),
          width: 28,
          decoration: BoxDecoration(
            color: const Color(0xFF7468E8),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          dayLabel,
          style: const TextStyle(fontSize: 10, color: Color(0xFF858A9B)),
        ),
      ],
    );
  }
}

class _TodayPanel extends StatelessWidget {
  const _TodayPanel({
    required this.date,
    required this.total,
    required this.entries,
    required this.assignmentById,
  });

  final DateTime date;
  final Duration total;
  final List<TimeEntry> entries;
  final Map<String, Assignment> assignmentById;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Today’s overview',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 6),
      Text(
        DateFormat.yMMMMEEEEd().format(date),
        style: const TextStyle(fontSize: 10, color: Color(0xFF9A9EAB)),
      ),
      const SizedBox(height: 24),
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            _formatHours(total),
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
          ),
          const Padding(
            padding: EdgeInsets.only(left: 8, bottom: 5),
            child: Text(
              'hours logged',
              style: TextStyle(fontSize: 10, color: Color(0xFF9A9EAB)),
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      if (entries.isEmpty)
        const Text(
          'No hours registered today.',
          style: TextStyle(fontSize: 11, color: Color(0xFF858A9B)),
        )
      else
        for (final entry in entries.take(3))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    assignmentById[entry.assignmentId]?.name ??
                        'Unknown assignment',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF555A6B),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _formatHours(entry.durationAt(date)),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (entry.isRunning) ...[
                  const SizedBox(width: 5),
                  const Icon(Icons.circle, size: 7, color: Color(0xFF58A47A)),
                ],
              ],
            ),
          ),
    ],
  );
}

class _HoursPanel extends StatelessWidget {
  const _HoursPanel({
    required this.total,
    required this.billable,
    required this.nonBillable,
  });

  final Duration total;
  final Duration billable;
  final Duration nonBillable;

  @override
  Widget build(BuildContext context) {
    final billableFraction = total.inSeconds == 0
        ? 0.0
        : billable.inSeconds / total.inSeconds;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Hours overview',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        const Text(
          'Billable and non-billable hours this month',
          style: TextStyle(fontSize: 10, color: Color(0xFF9A9EAB)),
        ),
        const SizedBox(height: 24),
        Text(
          '${_formatHours(total)} h',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 18),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 10,
            child: Container(
              width: double.infinity,
              color: const Color(0xFFE9EAF1),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: billableFraction.clamp(0.0, 1.0).toDouble(),
                child: const ColoredBox(color: Color(0xFF7468E8)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        _LegendRow(
          color: const Color(0xFF7468E8),
          label: 'Billable',
          value: _formatHours(billable),
        ),
        const SizedBox(height: 10),
        _LegendRow(
          color: const Color(0xFFE9EAF1),
          label: 'Non-billable',
          value: _formatHours(nonBillable),
        ),
      ],
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          label,
          style: const TextStyle(fontSize: 11, color: Color(0xFF858A9B)),
        ),
      ),
      Text(
        value,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
      ),
    ],
  );
}

class _DistributionPanel extends StatelessWidget {
  const _DistributionPanel({required this.items});
  final List<MapEntry<String, Duration>> items;

  @override
  Widget build(BuildContext context) {
    final totalSeconds = items.fold<int>(
      0,
      (sum, item) => sum + item.value.inSeconds,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Time distribution',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        const Text(
          'Where your time goes this month',
          style: TextStyle(fontSize: 10, color: Color(0xFF9A9EAB)),
        ),
        const SizedBox(height: 22),
        if (items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    Icons.pie_chart_outline,
                    size: 44,
                    color: Color(0xFFDCD9FB),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'No time entries this month',
                    style: TextStyle(fontSize: 11, color: Color(0xFF9A9EAB)),
                  ),
                ],
              ),
            ),
          )
        else
          for (final item in items.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF555A6B),
                          ),
                        ),
                      ),
                      Text(
                        _formatHours(item.value),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: totalSeconds == 0
                          ? 0
                          : item.value.inSeconds / totalSeconds,
                      minHeight: 6,
                      backgroundColor: const Color(0xFFEDEEF3),
                      color: const Color(0xFF7468E8),
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

DateTime _startOfWeek(DateTime date) {
  final day = DateTime(date.year, date.month, date.day);
  return day.subtract(Duration(days: day.weekday - DateTime.monday));
}

bool _sameDay(DateTime first, DateTime second) =>
    first.year == second.year &&
    first.month == second.month &&
    first.day == second.day;

Duration _totalDuration(Iterable<TimeEntry> entries, DateTime now) {
  return entries.fold(
    Duration.zero,
    (total, entry) => total + entry.durationAt(now),
  );
}

String _formatHours(Duration duration) {
  final minutes = duration.inMinutes;
  return (minutes / 60).toStringAsFixed(1);
}

extension on TimeEntry {
  Duration durationAt(DateTime now) {
    final end = endedAt ?? now;
    final duration = end.difference(startedAt);
    return duration.isNegative ? Duration.zero : duration;
  }
}
