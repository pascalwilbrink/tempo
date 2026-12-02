import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../application/public_holiday_providers.dart';
import '../domain/public_holiday.dart';

const _ink = Color(0xFF292D3D);
const _muted = Color(0xFF858A9A);
const _border = Color(0xFFE9EAF0);
const _danger = Color(0xFFCE5252);

/// Lists, adds and removes public holidays for a year. Changes are saved
/// immediately.
class ManageHolidaysDialog extends ConsumerStatefulWidget {
  const ManageHolidaysDialog({this.initialYear, super.key});

  final int? initialYear;

  @override
  ConsumerState<ManageHolidaysDialog> createState() =>
      _ManageHolidaysDialogState();
}

class _ManageHolidaysDialogState extends ConsumerState<ManageHolidaysDialog> {
  late int _year = widget.initialYear ?? DateTime.now().year;
  String? _error;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _error = null);
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _addOne() async {
    final holiday = await showDialog<PublicHoliday>(
      context: context,
      builder: (_) => _AddHolidayDialog(year: _year),
    );
    if (holiday == null) return;
    await _run(
      () => ref.read(publicHolidayRepositoryProvider).saveHolidays([holiday]),
    );
  }

  Future<void> _fillIn(List<PublicHoliday> existing) async {
    final calendars = ref.read(holidayCalendarsProvider);
    final selected = await showDialog<List<PublicHoliday>>(
      context: context,
      builder: (_) => _FillInDialog(
        year: _year,
        calendar: calendars.first,
        existing: {for (final holiday in existing) holiday.date},
      ),
    );
    if (selected == null || selected.isEmpty) return;
    await _run(
      () => ref.read(publicHolidayRepositoryProvider).saveHolidays(selected),
    );
  }

  @override
  Widget build(BuildContext context) {
    final holidaysAsync = ref.watch(publicHolidaysProvider(_year));
    final holidays = holidaysAsync.valueOrNull ?? const <PublicHoliday>[];
    final calendarName = ref.watch(holidayCalendarsProvider).first.name;

    return AlertDialog(
      title: Row(
        children: [
          const Expanded(child: Text('Public holidays')),
          IconButton(
            tooltip: 'Previous year',
            onPressed: () => setState(() => _year--),
            icon: const Icon(Icons.chevron_left),
          ),
          Text(
            '$_year',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          IconButton(
            tooltip: 'Next year',
            onPressed: () => setState(() => _year++),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Holidays are left out of expected hours, skipped when you '
              'book leave, and never trigger the daily reminder.',
              style: TextStyle(fontSize: 12, color: _muted),
            ),
            const SizedBox(height: 16),
            if (holidaysAsync.isLoading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (holidaysAsync.hasError)
              Text(
                'Could not load holidays: ${holidaysAsync.error}',
                style: const TextStyle(color: _danger),
              )
            else if (holidays.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAF9FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'No public holidays for $_year yet.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: _muted),
                ),
              )
            else
              Container(
                constraints: const BoxConstraints(maxHeight: 320),
                decoration: BoxDecoration(
                  border: Border.all(color: _border),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: holidays.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: _border),
                  itemBuilder: (context, index) {
                    final holiday = holidays[index];
                    final weekend = holiday.date.weekday >= DateTime.saturday;
                    return Padding(
                      padding: const EdgeInsets.only(left: 14, right: 4),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 96,
                            child: Text(
                              DateFormat('EEE d MMM').format(holiday.date),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              weekend
                                  ? '${holiday.name} (weekend)'
                                  : holiday.name,
                              style: const TextStyle(
                                fontSize: 12,
                                color: _muted,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove ${holiday.name}',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _run(
                              () => ref
                                  .read(publicHolidayRepositoryProvider)
                                  .removeHoliday(holiday.date),
                            ),
                            icon: const Icon(
                              Icons.close,
                              size: 16,
                              color: _muted,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: holidaysAsync.hasValue
                      ? () => _fillIn(holidays)
                      : null,
                  icon: const Icon(Icons.auto_awesome_outlined, size: 16),
                  label: Text('Add $calendarName holidays'),
                ),
                OutlinedButton.icon(
                  onPressed: _addOne,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add a day'),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: _danger)),
            ],
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _AddHolidayDialog extends StatefulWidget {
  const _AddHolidayDialog({required this.year});

  final int year;

  @override
  State<_AddHolidayDialog> createState() => _AddHolidayDialogState();
}

class _AddHolidayDialogState extends State<_AddHolidayDialog> {
  late DateTime _date = DateTime.now().year == widget.year
      ? DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day)
      : DateTime(widget.year);
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isEmpty) return;
    Navigator.pop(context, PublicHoliday(date: _date, name: _name.text.trim()));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add a holiday'),
    content: SizedBox(
      width: 380,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(widget.year - 1),
                lastDate: DateTime(widget.year + 1, 12, 31),
              );
              if (picked != null) setState(() => _date = picked);
            },
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Date',
                suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
              ),
              child: Text(DateFormat.yMMMEd().format(_date)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Name',
              hintText: 'e.g. Company day off',
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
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
        onPressed: _name.text.trim().isEmpty ? null : _submit,
        child: const Text('Add'),
      ),
    ],
  );
}

class _FillInDialog extends StatefulWidget {
  const _FillInDialog({
    required this.year,
    required this.calendar,
    required this.existing,
  });

  final int year;
  final HolidayCalendar calendar;
  final Set<DateTime> existing;

  @override
  State<_FillInDialog> createState() => _FillInDialogState();
}

class _FillInDialogState extends State<_FillInDialog> {
  late final _suggestions = widget.calendar.holidaysFor(widget.year);
  late final _selected = {
    for (final suggestion in _suggestions)
      if (suggestion.selectedByDefault &&
          !widget.existing.contains(suggestion.holiday.date))
        suggestion.holiday,
  };

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('${widget.calendar.name} holidays ${widget.year}'),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final suggestion in _suggestions)
              Builder(
                builder: (context) {
                  final holiday = suggestion.holiday;
                  final added = widget.existing.contains(holiday.date);
                  final subtitle = added ? 'Already added' : suggestion.note;
                  return CheckboxListTile(
                    value: added || _selected.contains(holiday),
                    onChanged: added
                        ? null
                        : (value) => setState(
                            () => value == true
                                ? _selected.add(holiday)
                                : _selected.remove(holiday),
                          ),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(
                      '${DateFormat('EEE d MMM').format(holiday.date)} · '
                      '${holiday.name}',
                    ),
                    subtitle: subtitle == null ? null : Text(subtitle),
                  );
                },
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _selected.isEmpty
            ? null
            : () => Navigator.pop(context, _selected.toList()),
        child: Text(
          _selected.isEmpty
              ? 'Add'
              : 'Add ${_selected.length} '
                    'holiday${_selected.length == 1 ? '' : 's'}',
        ),
      ),
    ],
  );
}
