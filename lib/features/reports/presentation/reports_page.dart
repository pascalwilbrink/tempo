import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../clients/domain/client.dart';
import '../../holidays/application/public_holiday_providers.dart';
import '../../leave/application/leave_providers.dart';
import '../../leave/domain/leave_day.dart';
import '../../settings/application/settings_providers.dart';
import '../../time_tracking/application/time_tracking_providers.dart';
import '../../time_tracking/domain/time_entry.dart';
import '../../work/application/work_providers.dart';
import '../../work/domain/assignment.dart';
import '../../work/domain/project.dart';
import '../domain/entries_csv.dart';
import '../domain/year_report.dart';
import '../../../core/theme/tempo_palette.dart';

Color get _ink => themed(const Color(0xFF292D3D));
Color get _muted => themed(const Color(0xFF858A9A));
Color get _subtle => themed(const Color(0xFFA0A4B1));
Color get _border => themed(const Color(0xFFE9EAF0));
Color get _grid => themed(const Color(0xFFEEF0F4));

/// Series colors (validated together against white for CVD and contrast).
Color get _loggedColor => themed(const Color(0xFF5A4BE5));
Color get _leaveColor => themed(const Color(0xFF34A36B));
Color get _expectedColor => themed(const Color(0xFFE8EAF1));

/// Saves the CSV export. Override in tests and previews.
final reportFileSaverProvider =
    Provider<Future<bool> Function(String fileName, Uint8List bytes)>(
      (ref) =>
          (fileName, bytes) async =>
              await FilePicker.saveFile(fileName: fileName, bytes: bytes) !=
              null,
    );

String _hours(double value, {int decimals = 1}) =>
    '${NumberFormat.decimalPatternDigits(decimalDigits: decimals).format(value)}h';

String _signedHours(double value) =>
    '${value >= 0 ? '+' : '−'}${_hours(value.abs())}';

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  int _year = DateTime.now().year;
  bool _exporting = false;

  Future<void> _export(List<TimeEntry> entries) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    try {
      final csv = entriesCsv(
        year: _year,
        entries: entries,
        assignments: ref.read(assignmentsProvider).valueOrNull ?? const [],
        projects: ref.read(projectsProvider).valueOrNull ?? const [],
        clients: ref.read(workClientsProvider).valueOrNull ?? const [],
      );
      // Byte-order mark so Excel opens the UTF-8 file correctly.
      final bytes = Uint8List.fromList(utf8.encode('﻿$csv'));
      final saved = await ref.read(reportFileSaverProvider)(
        'tempo-time-entries-$_year.csv',
        bytes,
      );
      if (saved) {
        messenger.showSnackBar(
          SnackBar(content: Text('Exported time entries for $_year.')),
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
    final entries = entriesAsync.valueOrNull ?? const <TimeEntry>[];
    final now = DateTime.now();
    final firstYear = entries.isEmpty
        ? now.year
        : entries.map((e) => e.startedAt.year).reduce(math.min);
    final lastYear = math.max(
      now.year,
      entries.isEmpty
          ? now.year
          : entries.map((e) => e.startedAt.year).reduce(math.max),
    );
    final years = [for (var y = lastYear; y >= firstYear; y--) y];

    final report = YearReport.compute(
      year: _year,
      today: now,
      entries: entries,
      assignments:
          ref.watch(assignmentsProvider).valueOrNull ?? const <Assignment>[],
      projects: ref.watch(projectsProvider).valueOrNull ?? const <Project>[],
      clients: ref.watch(workClientsProvider).valueOrNull ?? const <Client>[],
      leaveDays:
          ref.watch(leaveDaysProvider(_year)).valueOrNull ?? const <LeaveDay>[],
      holidays: ref.watch(publicHolidayDatesProvider(_year)),
      settings: ref.watch(settingsProvider),
    );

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
                _Header(
                  year: _year,
                  years: years,
                  onYearChanged: (year) => setState(() => _year = year),
                  exporting: _exporting,
                  onExport: entriesAsync.hasValue
                      ? () => _export(entries)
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
                      style: TextStyle(color: _muted),
                    ),
                  )
                else ...[
                  _StatTiles(report: report, today: now),
                  const SizedBox(height: 16),
                  _WorkingHoursCard(report: report),
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final client = _BreakdownCard(
                        title: 'Work hours by client',
                        shares: report.byClient,
                      );
                      final assignment = _BreakdownCard(
                        title: 'Work hours by assignment',
                        shares: report.byAssignment,
                      );
                      if (constraints.maxWidth < 760) {
                        return Column(
                          children: [
                            client,
                            const SizedBox(height: 16),
                            assignment,
                          ],
                        );
                      }
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: client),
                            const SizedBox(width: 16),
                            Expanded(child: assignment),
                          ],
                        ),
                      );
                    },
                  ),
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
    required this.year,
    required this.years,
    required this.onYearChanged,
    required this.exporting,
    required this.onExport,
  });

  final int year;
  final List<int> years;
  final ValueChanged<int> onYearChanged;
  final bool exporting;
  final VoidCallback? onExport;

  @override
  Widget build(BuildContext context) {
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'WORKSPACE  /  REPORTS & ANALYTICS',
          style: TextStyle(
            fontSize: 10,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
            color: _subtle,
          ),
        ),
        SizedBox(height: 14),
        Text(
          'Reports & analytics',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.7,
            color: _ink,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'A clearer picture of where your time goes.',
          style: TextStyle(fontSize: 13, color: _muted),
        ),
      ],
    );
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: themed(Colors.white),
            border: Border.all(color: _border),
            borderRadius: BorderRadius.circular(8),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: years.contains(year) ? year : years.first,
              icon: Icon(Icons.expand_more, size: 18, color: _muted),
              style: TextStyle(fontSize: 12, color: _ink),
              items: [
                for (final y in years)
                  DropdownMenuItem(
                    value: y,
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_today_outlined,
                          size: 14,
                          color: _muted,
                        ),
                        const SizedBox(width: 8),
                        Text('$y'),
                      ],
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value != null) onYearChanged(value);
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: exporting ? null : onExport,
          style: OutlinedButton.styleFrom(
            foregroundColor: _ink,
            backgroundColor: themed(Colors.white),
            side: BorderSide(color: _border),
            minimumSize: const Size(0, 38),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          icon: exporting
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.file_download_outlined, size: 17),
          label: const Text(
            'Export CSV',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 640) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, const SizedBox(height: 16), controls],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: title),
            controls,
          ],
        );
      },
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
      color: themed(Colors.white),
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );
}

class _StatTiles extends StatelessWidget {
  const _StatTiles({required this.report, required this.today});

  final YearReport report;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final change = report.changeFromPreviousPeriod;
    final share = report.billableShare;
    final average = report.averageDay;
    final inProgress = report.year == today.year;
    final tiles = [
      _StatTile(
        icon: Icons.schedule,
        tint: themed(const Color(0xFFF0EEFF)),
        iconColor: _loggedColor,
        label: 'Total hours',
        value: NumberFormat.decimalPattern().format(report.totalHours.round()),
        unit: 'h',
        foot: change == null
            ? 'No hours in ${report.year - 1} to compare'
            : 'vs ${inProgress ? 'same period ' : ''}${report.year - 1}',
        delta: change,
      ),
      _StatTile(
        icon: Icons.work_outline,
        tint: themed(const Color(0xFFEEF3FE)),
        iconColor: themed(const Color(0xFF4C6FD8)),
        label: 'Billable time',
        value: NumberFormat.decimalPattern().format(
          report.billableHours.round(),
        ),
        unit: 'h',
        foot: share == null
            ? 'No work hours yet'
            : '${(share * 100).round()}% of work hours',
      ),
      _StatTile(
        icon: Icons.show_chart,
        tint: themed(const Color(0xFFFFF4E8)),
        iconColor: themed(const Color(0xFFC8742A)),
        label: 'Average workday',
        value: average == null
            ? '—'
            : NumberFormat.decimalPatternDigits(
                decimalDigits: 1,
              ).format(average),
        unit: average == null ? null : 'h',
        foot:
            'Across ${report.daysWorked} day${report.daysWorked == 1 ? '' : 's'} '
            'with time logged',
      ),
      _StatTile(
        icon: Icons.bolt_outlined,
        tint: themed(const Color(0xFFEAF6EF)),
        iconColor: themed(const Color(0xFF2E8A5A)),
        label: 'Overtime',
        value:
            '${report.overtimeHours >= 0 ? '+' : '−'}'
            '${NumberFormat.decimalPatternDigits(decimalDigits: 1).format(report.overtimeHours.abs())}',
        unit: 'h',
        foot: inProgress
            ? 'Up to today, vs expected hours'
            : 'Whole year, vs expected hours',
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
    this.delta,
  });

  final IconData icon;
  final Color tint;
  final Color iconColor;
  final String label;
  final String value;
  final String? unit;
  final String foot;

  /// Fractional change, shown as a neutral chip (more hours isn't
  /// necessarily better).
  final double? delta;

  @override
  Widget build(BuildContext context) => _Card(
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
            if (delta != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                decoration: BoxDecoration(
                  color: themed(const Color(0xFFF2F3F6)),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      delta! >= 0 ? Icons.north_east : Icons.south_east,
                      size: 11,
                      color: _muted,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${(delta!.abs() * 100).toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: _muted,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Text(label, style: TextStyle(fontSize: 11, color: _muted)),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: value),
              if (unit != null)
                TextSpan(
                  text: ' $unit',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: _muted,
                  ),
                ),
            ],
          ),
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            color: _ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(foot, style: TextStyle(fontSize: 10, color: _subtle)),
      ],
    ),
  );
}

class _WorkingHoursCard extends StatefulWidget {
  const _WorkingHoursCard({required this.report});

  final YearReport report;

  @override
  State<_WorkingHoursCard> createState() => _WorkingHoursCardState();
}

class _WorkingHoursCardState extends State<_WorkingHoursCard> {
  bool _showTable = false;

  @override
  Widget build(BuildContext context) {
    final months = widget.report.months;
    final hasLeave = months.any((m) => m.leaveHours > 0);
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Working hours',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Monthly hours compared to expected',
                      style: TextStyle(fontSize: 11, color: _muted),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _showTable = !_showTable),
                icon: Icon(
                  _showTable ? Icons.bar_chart : Icons.table_rows_outlined,
                  size: 16,
                ),
                label: Text(_showTable ? 'Show chart' : 'Show table'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              _LegendItem(color: _loggedColor, label: 'Logged'),
              if (hasLeave) _LegendItem(color: _leaveColor, label: 'Leave'),
              _LegendItem(color: _expectedColor, label: 'Expected'),
            ],
          ),
          const SizedBox(height: 16),
          _showTable
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _MonthTable(months: months),
                    const SizedBox(height: 10),
                    Text(
                      'Difference compares with expected hours up to today, '
                      'so the total matches Overtime.',
                      style: TextStyle(fontSize: 10, color: _subtle),
                    ),
                  ],
                )
              : SizedBox(height: 280, child: _MonthChart(months: months)),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(fontSize: 11, color: _muted)),
    ],
  );
}

/// A clean axis step (1, 2, 2.5 or 5 × 10ⁿ) giving about four intervals.
double _niceStep(double max) {
  if (max <= 0) return 10;
  final raw = max / 4;
  final magnitude = math
      .pow(10, (math.log(raw) / math.ln10).floor())
      .toDouble();
  for (final factor in [1.0, 2.0, 2.5, 5.0, 10.0]) {
    if (raw <= factor * magnitude) return factor * magnitude;
  }
  return 10 * magnitude;
}

class _MonthChart extends StatelessWidget {
  const _MonthChart({required this.months});

  final List<MonthReport> months;

  @override
  Widget build(BuildContext context) {
    final peak = months.fold<double>(
      0,
      (max, m) => math.max(max, math.max(m.totalHours, m.expectedHours)),
    );
    final step = _niceStep(peak);
    final maxY = math.max(step, (peak / step).ceil() * step);

    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep air between bars: at most 20px, about half a month's slot.
        final slot = (constraints.maxWidth - 40) / months.length;
        final barWidth = (slot * 0.55).clamp(4.0, 20.0);
        return _chart(maxY, step, barWidth);
      },
    );
  }

  Widget _chart(double maxY, double step, double barWidth) {
    return BarChart(
      BarChartData(
        maxY: maxY,
        minY: 0,
        alignment: BarChartAlignment.spaceAround,
        borderData: FlBorderData(
          show: true,
          border: Border(bottom: BorderSide(color: _border)),
        ),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: step,
          getDrawingHorizontalLine: (_) => FlLine(color: _grid, strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              interval: step,
              getTitlesWidget: (value, meta) => SideTitleWidget(
                meta: meta,
                child: Text(
                  NumberFormat.decimalPattern().format(value.round()),
                  style: TextStyle(fontSize: 10, color: _subtle),
                ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) => SideTitleWidget(
                meta: meta,
                child: Text(
                  DateFormat.MMM().format(months[value.toInt()].month),
                  style: TextStyle(fontSize: 11, color: _muted),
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
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            maxContentWidth: 240,
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final month = months[group.x];
              // On the tooltip, which is dark in both themes.
              const detail = TextStyle(color: Color(0xFFC9CCD6), fontSize: 11);
              return BarTooltipItem(
                '${_hours(month.totalHours)}\n',
                const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
                textAlign: TextAlign.left,
                children: [
                  TextSpan(
                    text: '${DateFormat.yMMMM().format(month.month)}\n',
                    style: detail,
                  ),
                  TextSpan(
                    text: '${_hours(month.loggedHours)} logged',
                    style: detail,
                  ),
                  if (month.leaveHours > 0)
                    TextSpan(
                      text: '\n${_hours(month.leaveHours)} leave',
                      style: detail,
                    ),
                  TextSpan(
                    text: '\n${_hours(month.expectedHours)} expected',
                    style: detail,
                  ),
                  if (month.difference != null)
                    TextSpan(
                      text:
                          '\n${_signedHours(month.difference!)} '
                          '${month.expectedSoFarHours < month.expectedHours ? 'so far' : 'vs expected'}',
                      style: detail,
                    ),
                ],
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < months.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: months[i].totalHours,
                  width: barWidth,
                  color: _loggedColor,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                  rodStackItems: months[i].leaveHours > 0
                      ? [
                          BarChartRodStackItem(
                            0,
                            months[i].loggedHours,
                            _loggedColor,
                          ),
                          BarChartRodStackItem(
                            months[i].loggedHours,
                            months[i].totalHours,
                            _leaveColor,
                            // Surface-colored gap between the segments.
                            borderSide: BorderSide(
                              color: themed(Colors.white),
                              width: 1,
                            ),
                          ),
                        ]
                      : null,
                  backDrawRodData: BackgroundBarChartRodData(
                    show: true,
                    toY: months[i].expectedHours,
                    color: _expectedColor,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _MonthTable extends StatelessWidget {
  const _MonthTable({required this.months});

  final List<MonthReport> months;

  @override
  Widget build(BuildContext context) {
    final header = TextStyle(
      fontSize: 9,
      letterSpacing: 1,
      fontWeight: FontWeight.w700,
      color: _subtle,
    );
    final cell = TextStyle(
      fontSize: 12,
      color: _ink,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    TableRow row(List<String> values, TextStyle style, {bool total = false}) =>
        TableRow(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: total ? Colors.transparent : _border),
            ),
          ),
          children: [
            for (var i = 0; i < values.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
                child: Text(
                  values[i],
                  textAlign: i == 0 ? TextAlign.left : TextAlign.right,
                  style: total
                      ? style.copyWith(fontWeight: FontWeight.w700)
                      : style,
                ),
              ),
          ],
        );
    double sum(double Function(MonthReport) f) =>
        months.fold(0, (s, m) => s + f(m));
    return Table(
      columnWidths: const {0: FlexColumnWidth(1.4)},
      children: [
        row(['MONTH', 'LOGGED', 'LEAVE', 'EXPECTED', 'DIFFERENCE'], header),
        for (final m in months)
          row([
            DateFormat.MMMM().format(m.month),
            _hours(m.loggedHours),
            _hours(m.leaveHours),
            _hours(m.expectedHours),
            m.difference == null ? '—' : _signedHours(m.difference!),
          ], cell),
        row(
          [
            'Total',
            _hours(sum((m) => m.loggedHours)),
            _hours(sum((m) => m.leaveHours)),
            _hours(sum((m) => m.expectedHours)),
            _signedHours(sum((m) => m.difference ?? 0)),
          ],
          cell,
          total: true,
        ),
      ],
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({required this.title, required this.shares});

  final String title;
  final List<ShareOfHours> shares;

  @override
  Widget build(BuildContext context) {
    final total = shares.fold<double>(0, (sum, share) => sum + share.hours);
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Worked and overtime hours',
            style: TextStyle(fontSize: 11, color: _muted),
          ),
          const SizedBox(height: 16),
          if (shares.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No work hours logged this year.',
                style: TextStyle(fontSize: 12, color: _muted),
              ),
            ),
          for (final share in shares)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Tooltip(
                message:
                    '${share.label}: ${_hours(share.hours)} '
                    '(${(share.hours / total * 100).toStringAsFixed(1)}%)',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: share.label),
                                if (share.detail != null)
                                  TextSpan(
                                    text: '  ${share.detail}',
                                    style: TextStyle(color: _subtle),
                                  ),
                              ],
                            ),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: _ink),
                          ),
                        ),
                        Text(
                          '${_hours(share.hours, decimals: 0)} · '
                          '${(share.hours / total * 100).round()}%',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: total == 0 ? 0 : share.hours / total,
                        minHeight: 6,
                        backgroundColor: themed(const Color(0xFFF0EEFD)),
                        color: _loggedColor,
                      ),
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
