import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../holidays/application/public_holiday_providers.dart';
import '../../settings/application/settings_providers.dart';
import '../application/leave_providers.dart';
import '../domain/leave_allowance.dart';
import '../domain/leave_balance.dart';
import '../domain/leave_day.dart';
import '../../../core/theme/tempo_palette.dart';

Color get _ink => themed(const Color(0xFF292D3D));
Color get _muted => themed(const Color(0xFF858A9A));
Color get _subtle => themed(const Color(0xFFA0A4B1));
Color get _purple => themed(const Color(0xFF5A4BE5));
Color get _border => themed(const Color(0xFFE9EAF0));
Color get _available => themed(const Color(0xFFF0F1F5));
Color get _holidayColor => themed(const Color(0xFFF6DDB0));

Color get _vacationColor => themed(const Color(0xFF77B28C));
Color get _vacationTint => themed(const Color(0xFFEAF5EE));
Color get _rndColor => themed(const Color(0xFF8A7DEA));
Color get _rndTint => themed(const Color(0xFFF0EEFF));

Color _colorFor(LeaveType type) => switch (type) {
  LeaveType.vacation => _vacationColor,
  LeaveType.rnd => _rndColor,
};

/// Hours without trailing zeros: `8`, `7.5`, `12.25`.
String _formatHours(double value) => NumberFormat.decimalPatternDigits(
  decimalDigits: 2,
).format(value).replaceFirst(RegExp(r'[.,]?0+$'), '');

String _formatRange(DateRange range) {
  final start = range.start;
  final end = range.end;
  if (start == end) return DateFormat('MMM d').format(start);
  if (start.month == end.month) {
    return '${DateFormat('MMM d').format(start)} – ${end.day}';
  }
  return '${DateFormat('MMM d').format(start)} – '
      '${DateFormat('MMM d').format(end)}';
}

class LeavePage extends ConsumerStatefulWidget {
  const LeavePage({super.key});

  @override
  ConsumerState<LeavePage> createState() => _LeavePageState();
}

class _LeavePageState extends ConsumerState<LeavePage> {
  int _year = DateTime.now().year;

  Future<void> _run(Future<void> Function() action, String success) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(success)));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  Future<void> _configureAllowances(LeaveAllowance? current) async {
    final result = await showDialog<LeaveAllowance>(
      context: context,
      builder: (_) => _AllowanceDialog(
        year: _year,
        initial: current,
        hoursPerDay: ref.read(settingsProvider).hoursPerDay,
      ),
    );
    if (result == null || !mounted) return;
    await _run(
      () => ref.read(leaveRepositoryProvider).saveAllowance(result),
      'Allowances for $_year saved.',
    );
  }

  Future<void> _book({
    required LeaveType type,
    DateTime? date,
    required List<LeaveDay> existing,
  }) async {
    final initialDate =
        date ??
        (DateTime.now().year == _year ? dateOnly(DateTime.now()) : null) ??
        DateTime(_year);
    final result = await showDialog<_Booking>(
      context: context,
      builder: (_) => _BookingDialog(
        type: type,
        initialDate: initialDate,
        existing: {for (final day in existing) day.date: day},
      ),
    );
    if (result == null || !mounted) return;
    final total = result.dates.length * result.hours;
    await _run(
      () => ref
          .read(leaveRepositoryProvider)
          .bookDays(
            type: result.type,
            dates: result.dates,
            hours: result.hours,
            note: result.note,
          ),
      '${_formatHours(total)}h of ${result.type.shortLabel} booked.',
    );
  }

  Future<void> _openDay(DateTime date, LeaveDay? booked, List<LeaveDay> all) {
    if (booked == null) {
      return _book(type: LeaveType.vacation, date: date, existing: all);
    }
    return _removeDay(booked);
  }

  Future<void> _removeDay(LeaveDay day) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove ${day.type.shortLabel} leave?'),
        content: Text(
          '${ref.read(settingsProvider).dateFormat.format(day.date)} · '
          '${_formatHours(day.hours)}h'
          '${day.note == null ? '' : '\n${day.note}'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: themed(const Color(0xFFCE5252)),
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(
      () => ref.read(leaveRepositoryProvider).removeDay(day.date),
      'Leave removed.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final allowanceAsync = ref.watch(leaveAllowanceProvider(_year));
    final daysAsync = ref.watch(leaveDaysProvider(_year));
    final allowance = allowanceAsync.valueOrNull;
    final days = daysAsync.valueOrNull ?? const <LeaveDay>[];
    final loading = allowanceAsync.isLoading || daysAsync.isLoading;
    final error = allowanceAsync.error ?? daysAsync.error;
    final now = DateTime.now();

    LeaveBalance balanceFor(LeaveType type) => LeaveBalance.compute(
      type: type,
      allowance: allowance?.hoursFor(type) ?? 0,
      days: days,
      today: now,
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
                const _Header(),
                const SizedBox(height: 24),
                _AllowanceBanner(
                  year: _year,
                  configured: allowance != null,
                  onConfigure: () => _configureAllowances(allowance),
                ),
                const SizedBox(height: 16),
                if (error != null)
                  _Message(
                    icon: Icons.error_outline,
                    text: 'Could not load leave: $error',
                  )
                else if (loading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cards = [
                        for (final type in LeaveType.values)
                          _BalanceCard(
                            balance: balanceFor(type),
                            configured: allowance != null,
                            onConfigure: () => _configureAllowances(allowance),
                            onBook: () => _book(type: type, existing: days),
                          ),
                      ];
                      if (constraints.maxWidth < 760) {
                        return Column(
                          children: [
                            cards[0],
                            const SizedBox(height: 16),
                            cards[1],
                          ],
                        );
                      }
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: cards[0]),
                            const SizedBox(width: 16),
                            Expanded(child: cards[1]),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  _LeaveCalendar(
                    year: _year,
                    days: days,
                    holidays: {
                      for (final holiday
                          in ref
                                  .watch(publicHolidaysProvider(_year))
                                  .valueOrNull ??
                              const [])
                        holiday.date: holiday.name,
                    },
                    today: dateOnly(now),
                    onYearChanged: (year) => setState(() => _year = year),
                    onDayTap: (date, booked) => _openDay(date, booked, days),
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
  const _Header();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'WORKSPACE  /  LEAVE & ALLOWANCES',
        style: TextStyle(
          fontSize: 10,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: _subtle,
        ),
      ),
      SizedBox(height: 14),
      Text(
        'Leave & allowances',
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.7,
          color: _ink,
        ),
      ),
      SizedBox(height: 6),
      Text(
        'Make time for the things that matter outside work.',
        style: TextStyle(fontSize: 13, color: _muted),
      ),
    ],
  );
}

class _AllowanceBanner extends StatelessWidget {
  const _AllowanceBanner({
    required this.year,
    required this.configured,
    required this.onConfigure,
  });

  final int year;
  final bool configured;
  final VoidCallback onConfigure;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'YOUR $year ALLOWANCES',
          style: TextStyle(
            fontSize: 10,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
            color: _muted,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Time away, thoughtfully planned.',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.3,
            color: _ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          configured
              ? 'Keep an eye on your balance and make space for a little '
                    'breathing room.'
              : 'Set your vacation and R&D allowance for $year to start '
                    'tracking your balance.',
          style: TextStyle(fontSize: 12, color: _muted),
        ),
      ],
    );
    final button = OutlinedButton.icon(
      onPressed: onConfigure,
      style: OutlinedButton.styleFrom(
        backgroundColor: themed(Colors.white),
        foregroundColor: _ink,
        side: BorderSide(color: _border),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: const Icon(Icons.tune, size: 16),
      label: Text(
        configured ? 'Configure allowances' : 'Set up allowances',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: themed(const Color(0xFFF1F0FF)),
        border: Border.all(color: themed(const Color(0xFFE4E1FB))),
        borderRadius: BorderRadius.circular(14),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [text, const SizedBox(height: 16), button],
            );
          }
          return Row(
            children: [
              Expanded(child: text),
              const SizedBox(width: 16),
              button,
            ],
          );
        },
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.configured,
    required this.onConfigure,
    required this.onBook,
  });

  final LeaveBalance balance;
  final bool configured;
  final VoidCallback onConfigure;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    final type = balance.type;
    final color = _colorFor(type);
    final isVacation = type == LeaveType.vacation;
    final next = balance.nextPlanned;
    final overBooked = balance.remaining < 0;

    return Container(
      padding: const EdgeInsets.all(20),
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
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: isVacation ? _vacationTint : _rndTint,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  isVacation
                      ? Icons.calendar_month_outlined
                      : Icons.auto_awesome_outlined,
                  size: 18,
                  color: isVacation ? themed(const Color(0xFF5FA27A)) : _purple,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      type.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Annual allowance',
                      style: TextStyle(fontSize: 11, color: _muted),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                icon: Icon(Icons.more_horiz, color: _muted, size: 20),
                onSelected: (value) =>
                    value == 'configure' ? onConfigure() : onBook(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'book',
                    child: Text(isVacation ? 'Plan time off' : 'Log R&D day'),
                  ),
                  const PopupMenuItem(
                    value: 'configure',
                    child: Text('Edit allowance'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                configured ? _formatHours(balance.remaining) : '—',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1,
                  color: overBooked ? themed(const Color(0xFFCE5252)) : _ink,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                overBooked ? 'hours over allowance' : 'hours remaining',
                style: TextStyle(fontSize: 12, color: _muted),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              children: [
                LinearProgressIndicator(
                  value: balance.bookedFraction,
                  minHeight: 6,
                  backgroundColor: _available,
                  color: color.withValues(alpha: 0.35),
                ),
                LinearProgressIndicator(
                  value: balance.usedFraction,
                  minHeight: 6,
                  backgroundColor: Colors.transparent,
                  color: color,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Wraps on narrow cards, where three hour values don't fit.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 16,
            runSpacing: 4,
            children: [
              _Stat(
                value: '${_formatHours(balance.allowance)}h',
                label: 'allowance',
              ),
              _Stat(value: '${_formatHours(balance.used)}h', label: 'used'),
              _Stat(
                value: '${_formatHours(balance.planned)}h',
                label: 'planned',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: _border),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  isVacation
                      ? TextSpan(
                          children: [
                            TextSpan(
                              text: next == null
                                  ? 'Nothing planned yet'
                                  : 'Next planned  ',
                            ),
                            if (next != null)
                              TextSpan(
                                text: _formatRange(next),
                                style: TextStyle(
                                  color: _ink,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        )
                      : const TextSpan(
                          text: 'Use it for learning and exploration',
                        ),
                  style: TextStyle(fontSize: 11, color: _muted),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                onPressed: onBook,
                style: TextButton.styleFrom(
                  foregroundColor: _purple,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  visualDensity: VisualDensity.compact,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isVacation ? 'Plan time off' : 'Log R&D day',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(Icons.chevron_right, size: 16),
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

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: value,
          style: TextStyle(fontWeight: FontWeight.w700, color: _ink),
        ),
        TextSpan(text: ' $label'),
      ],
    ),
    style: TextStyle(fontSize: 10, color: _muted),
  );
}

class _LeaveCalendar extends StatelessWidget {
  const _LeaveCalendar({
    required this.year,
    required this.days,
    required this.holidays,
    required this.today,
    required this.onYearChanged,
    required this.onDayTap,
  });

  final int year;
  final List<LeaveDay> days;

  /// Public holiday names by date.
  final Map<DateTime, String> holidays;
  final DateTime today;
  final ValueChanged<int> onYearChanged;
  final void Function(DateTime date, LeaveDay? booked) onDayTap;

  @override
  Widget build(BuildContext context) {
    final booked = {for (final day in days) day.date: day};

    return Container(
      padding: const EdgeInsets.all(20),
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Leave calendar',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Planned and used days across the year',
                      style: TextStyle(fontSize: 11, color: _muted),
                    ),
                  ],
                ),
              ),
              _YearButton(
                icon: Icons.chevron_left,
                tooltip: 'Previous year',
                onPressed: () => onYearChanged(year - 1),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  '$year',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
              ),
              _YearButton(
                icon: Icons.chevron_right,
                tooltip: 'Next year',
                onPressed: () => onYearChanged(year + 1),
              ),
            ],
          ),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final columns = width >= 960
                  ? 6
                  : width >= 640
                  ? 4
                  : width >= 400
                  ? 3
                  : 2;
              const spacing = 16.0;
              final monthWidth = (width - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: 24,
                children: [
                  for (var month = 1; month <= 12; month++)
                    SizedBox(
                      width: monthWidth,
                      child: _MonthGrid(
                        year: year,
                        month: month,
                        booked: booked,
                        holidays: holidays,
                        today: today,
                        onDayTap: onDayTap,
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          Divider(height: 1, color: _border),
          const SizedBox(height: 14),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              _Legend(color: _vacationColor, label: 'Vacation'),
              _Legend(color: _rndColor, label: 'R&D'),
              _Legend(color: _available, label: 'Available'),
              _Legend(color: _holidayColor, label: 'Public holiday'),
              _Legend(color: _vacationColor, label: 'Planned', faded: true),
            ],
          ),
        ],
      ),
    );
  }
}

class _YearButton extends StatelessWidget {
  const _YearButton({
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
        side: BorderSide(color: _border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
      icon: Icon(icon, size: 16, color: _muted),
    ),
  );
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.year,
    required this.month,
    required this.booked,
    required this.holidays,
    required this.today,
    required this.onDayTap,
  });

  final int year;
  final int month;
  final Map<DateTime, LeaveDay> booked;
  final Map<DateTime, String> holidays;
  final DateTime today;
  final void Function(DateTime date, LeaveDay? booked) onDayTap;

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateTime(year, month + 1, 0).day;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          DateFormat.MMM().format(DateTime(year, month)),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 3,
          crossAxisSpacing: 3,
          children: [
            for (var day = 1; day <= daysInMonth; day++)
              _DayCell(
                date: DateTime(year, month, day),
                booked: booked[DateTime(year, month, day)],
                holiday: holidays[DateTime(year, month, day)],
                today: today,
                onTap: onDayTap,
              ),
          ],
        ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.booked,
    required this.today,
    required this.onTap,
    this.holiday,
  });

  final DateTime date;
  final LeaveDay? booked;

  /// Name of the public holiday on this date, if any.
  final String? holiday;
  final DateTime today;
  final void Function(DateTime date, LeaveDay? booked) onTap;

  @override
  Widget build(BuildContext context) {
    final day = booked;
    final planned = day != null && date.isAfter(today);
    final color = day != null
        ? _colorFor(day.type).withValues(alpha: planned ? 0.45 : 1)
        : holiday != null
        ? _holidayColor
        : _available;
    final label = [DateFormat.yMMMEd().format(date), ?holiday].join(' · ');
    final tooltip = day == null
        ? label
        : '$label · ${day.type.shortLabel} ${_formatHours(day.hours)}h'
              '${planned ? ' (planned)' : ''}'
              '${day.note == null ? '' : '\n${day.note}'}';

    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 300),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(3),
        child: InkWell(
          borderRadius: BorderRadius.circular(3),
          onTap: () => onTap(date, day),
          child: date == today
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: _purple, width: 1.5),
                    borderRadius: BorderRadius.circular(3),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label, this.faded = false});

  final Color color;
  final String label;
  final bool faded;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          color: faded ? color.withValues(alpha: 0.45) : color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(fontSize: 10, color: _muted)),
    ],
  );
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: themed(Colors.white),
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Icon(icon, color: _muted),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text, style: TextStyle(color: _muted)),
        ),
      ],
    ),
  );
}

class _AllowanceDialog extends StatefulWidget {
  const _AllowanceDialog({
    required this.year,
    required this.hoursPerDay,
    this.initial,
  });

  final int year;
  final LeaveAllowance? initial;

  /// For the default allowance of 25 days, in hours.
  final double hoursPerDay;

  @override
  State<_AllowanceDialog> createState() => _AllowanceDialogState();
}

class _AllowanceDialogState extends State<_AllowanceDialog> {
  late final _vacation = TextEditingController(
    text: _formatHours(
      widget.initial?.vacationHours ?? 25 * widget.hoursPerDay,
    ),
  );
  late final _rnd = TextEditingController(
    text: _formatHours(widget.initial?.rndHours ?? 0),
  );
  late final _carryOver = TextEditingController(
    text: _formatHours(widget.initial?.carryOverHours ?? 0),
  );
  String? _error;

  @override
  void dispose() {
    _vacation.dispose();
    _rnd.dispose();
    _carryOver.dispose();
    super.dispose();
  }

  double? _parse(TextEditingController controller) =>
      double.tryParse(controller.text.trim().replaceAll(',', '.'));

  void _submit() {
    final vacation = _parse(_vacation);
    final rnd = _parse(_rnd);
    final carryOver = _parse(_carryOver);
    if (vacation == null || rnd == null || carryOver == null) {
      setState(() => _error = 'Enter a number in every field.');
      return;
    }
    if (vacation < 0 || rnd < 0 || carryOver < 0) {
      setState(() => _error = 'Allowances cannot be negative.');
      return;
    }
    Navigator.pop(
      context,
      LeaveAllowance(
        year: widget.year,
        vacationHours: vacation,
        rndHours: rnd,
        carryOverHours: carryOver,
      ),
    );
  }

  Widget _field(TextEditingController controller, String label, String hint) =>
      TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
        decoration: InputDecoration(labelText: label, helperText: hint),
        onSubmitted: (_) => _submit(),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Allowances for ${widget.year}'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _field(_vacation, 'Vacation hours', 'Paid time off per year'),
          const SizedBox(height: 12),
          _field(_rnd, 'R&D hours', 'Learning and exploration time per year'),
          const SizedBox(height: 12),
          _field(
            _carryOver,
            'Carry-over hours from ${widget.year - 1}',
            "Added to this year's vacation allowance",
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: themed(const Color(0xFFCE5252))),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Save')),
    ],
  );
}

class _Booking {
  const _Booking({
    required this.type,
    required this.dates,
    required this.hours,
    this.note,
  });

  final LeaveType type;
  final List<DateTime> dates;

  /// Hours of leave on each of [dates].
  final double hours;
  final String? note;
}

class _BookingDialog extends ConsumerStatefulWidget {
  const _BookingDialog({
    required this.type,
    required this.initialDate,
    required this.existing,
  });

  final LeaveType type;
  final DateTime initialDate;
  final Map<DateTime, LeaveDay> existing;

  @override
  ConsumerState<_BookingDialog> createState() => _BookingDialogState();
}

class _BookingDialogState extends ConsumerState<_BookingDialog> {
  late LeaveType _type = widget.type;
  late DateTime _start = widget.initialDate;
  late DateTime _end = widget.initialDate;
  bool _skipWeekends = true;
  final _note = TextEditingController();
  late final _hours = TextEditingController(
    text: _formatHours(ref.read(settingsProvider).hoursPerDay),
  );

  @override
  void dispose() {
    _note.dispose();
    _hours.dispose();
    super.dispose();
  }

  /// Hours per day entered, or null when not a valid number in 0–24.
  double? get _hoursPerDay {
    final value = double.tryParse(_hours.text.trim().replaceAll(',', '.'));
    return value != null && value > 0 && value <= 24 ? value : null;
  }

  List<DateTime> get _dates => datesInRange(
    _start,
    _end,
    skipWeekends: _skipWeekends,
    excluded: _skipWeekends
        ? {
            for (var year = _start.year; year <= _end.year; year++)
              ...ref.watch(publicHolidayDatesProvider(year)),
          }
        : const {},
  );

  Future<void> _pick({required bool start}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: start ? _start : _end,
      firstDate: DateTime(_start.year - 2),
      lastDate: DateTime(_start.year + 3, 12, 31),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _start = picked;
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = picked;
        if (_end.isBefore(_start)) _start = _end;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final dates = _dates;
    final hours = _hoursPerDay;
    final overwrites = dates
        .where((date) => widget.existing[date] != null)
        .length;
    final format = DateFormat.yMMMEd();

    return AlertDialog(
      title: Text(
        _type == LeaveType.vacation ? 'Plan time off' : 'Log R&D day',
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<LeaveType>(
              segments: [
                for (final type in LeaveType.values)
                  ButtonSegment(value: type, label: Text(type.shortLabel)),
              ],
              selected: {_type},
              onSelectionChanged: (value) =>
                  setState(() => _type = value.first),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _DateField(
                    label: 'From',
                    value: format.format(_start),
                    onTap: () => _pick(start: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _DateField(
                    label: 'To',
                    value: format.format(_end),
                    onTap: () => _pick(start: false),
                  ),
                ),
              ],
            ),
            CheckboxListTile(
              value: _skipWeekends,
              onChanged: (value) =>
                  setState(() => _skipWeekends = value ?? true),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text(
                'Skip weekends and public holidays',
                style: TextStyle(fontSize: 13),
              ),
            ),
            TextField(
              controller: _hours,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                labelText: 'Hours per day',
                helperText: 'e.g. 4 for a half day',
                errorText: hours == null
                    ? 'Enter hours between 0 and 24'
                    : null,
                suffixText: 'h',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. Family trip',
              ),
            ),
            const SizedBox(height: 14),
            Text(
              dates.isEmpty
                  ? 'No days selected.'
                  : '${dates.length} day${dates.length == 1 ? '' : 's'}'
                        '${hours == null ? '' : ', ${_formatHours(dates.length * hours)}h in total,'}'
                        ' will be booked as ${_type.shortLabel}.'
                        '${overwrites > 0 ? ' $overwrites already booked '
                                  'day${overwrites == 1 ? '' : 's'} will be '
                                  'replaced.' : ''}',
              style: TextStyle(fontSize: 12, color: _muted),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: dates.isEmpty || hours == null
              ? null
              : () => Navigator.pop(
                  context,
                  _Booking(
                    type: _type,
                    dates: dates,
                    hours: hours,
                    note: _note.text,
                  ),
                ),
          child: const Text('Book'),
        ),
      ],
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: const Icon(Icons.calendar_today_outlined, size: 16),
      ),
      child: Text(value, style: const TextStyle(fontSize: 13)),
    ),
  );
}
