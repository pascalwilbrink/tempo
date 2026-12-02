import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../clients/domain/client.dart';
import '../../templates/application/template_providers.dart';
import '../../templates/domain/time_entry_template.dart';
import '../../work/application/work_providers.dart';
import '../../work/domain/assignment.dart';
import '../../work/domain/project.dart';
import '../application/time_tracking_providers.dart';
import '../domain/entry_draft.dart';
import '../domain/time_entry.dart';
import '../../../core/theme/tempo_palette.dart';

Color get _ink => themed(const Color(0xFF292D3D));
Color get _muted => themed(const Color(0xFF858A9A));
Color get _subtle => themed(const Color(0xFFA0A4B1));
Color get _purple => themed(const Color(0xFF5A4BE5));
Color get _border => themed(const Color(0xFFE9EAF0));
Color get _danger => themed(const Color(0xFFCE5252));

String _formatHours(double hours) =>
    hours == hours.roundToDouble() ? '${hours.toInt()}' : '$hours';

/// Opens the "Log your hours" dialog. Edits [entry] when given (completed
/// entries only), otherwise creates a new entry on [date] (today by
/// default). Returns true when something was saved.
Future<bool> showTimeEntryDialog(
  BuildContext context,
  WidgetRef ref, {
  TimeEntry? entry,
  DateTime? date,
}) async {
  assert(entry == null || !entry.isRunning, 'Stop running entries first.');
  final assignments =
      (ref.read(assignmentsProvider).valueOrNull ?? const <Assignment>[])
          .where((a) => !a.isArchived || a.id == entry?.assignmentId)
          .toList();
  if (assignments.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Create an assignment before logging time.'),
      ),
    );
    return false;
  }
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _TimeEntryDialog(
      entry: entry,
      initialDate: date ?? entry?.startedAt ?? DateTime.now(),
      assignments: assignments,
    ),
  );
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(entry == null ? 'Time logged.' : 'Entry updated.'),
      ),
    );
  }
  return saved == true;
}

class _TimeEntryDialog extends ConsumerStatefulWidget {
  const _TimeEntryDialog({
    required this.entry,
    required this.initialDate,
    required this.assignments,
  });

  final TimeEntry? entry;
  final DateTime initialDate;
  final List<Assignment> assignments;

  @override
  ConsumerState<_TimeEntryDialog> createState() => _TimeEntryDialogState();
}

class _TimeEntryDialogState extends ConsumerState<_TimeEntryDialog> {
  late DateTime _date = DateTime(
    widget.initialDate.year,
    widget.initialDate.month,
    widget.initialDate.day,
  );
  late final _hours = TextEditingController(
    text: widget.entry == null
        ? '8'
        : _formatHours(
            (widget.entry!.duration.inMinutes / 60 * 100).round() / 100,
          ),
  );
  late final _description = TextEditingController(
    text: widget.entry?.description,
  );
  late String _assignmentId =
      widget.assignments.any((a) => a.id == widget.entry?.assignmentId)
      ? widget.entry!.assignmentId
      : widget.assignments.first.id;
  late TimeEntryType _type = widget.entry?.type ?? TimeEntryType.worked;

  /// Start minute chosen by the user (or kept from the edited entry); null
  /// means "after the last entry that day".
  late int? _startMinute = widget.entry == null
      ? null
      : widget.entry!.startedAt.hour * 60 + widget.entry!.startedAt.minute;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.entry != null;

  @override
  void dispose() {
    _hours.dispose();
    _description.dispose();
    super.dispose();
  }

  int _defaultStart() {
    final templates =
        ref.read(templatesProvider).valueOrNull ?? const <TimeEntryTemplate>[];
    final defaultId = ref
        .read(weekdayDefaultsProvider)
        .valueOrNull?[_date.weekday];
    final template = templates.where((t) => t.id == defaultId).firstOrNull;
    final entries = (ref.read(timeEntriesProvider).valueOrNull ?? [])
        .where((e) => e.id != widget.entry?.id)
        .toList();
    return suggestedStartMinute(
      date: _date,
      entries: entries,
      fallbackMinute: template?.startMinute ?? 9 * 60,
    );
  }

  int get _start => _startMinute ?? _defaultStart();

  String _time(int minute) =>
      TimeOfDay(hour: (minute ~/ 60) % 24, minute: minute % 60).format(context);

  void _applyTemplate(TimeEntryTemplate template) {
    setState(() {
      _hours.text = _formatHours(
        (template.duration.inMinutes / 60 * 100).round() / 100,
      );
      _type = template.type;
      _startMinute = template.startMinute;
      if (template.notes != null) _description.text = template.notes!;
      if (widget.assignments.any((a) => a.id == template.assignmentId)) {
        _assignmentId = template.assignmentId!;
      }
      _error = null;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(_date.year - 5),
      lastDate: DateTime(DateTime.now().year + 1, 12, 31),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickStart() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: (_start ~/ 60) % 24, minute: _start % 60),
    );
    if (picked != null) {
      setState(() => _startMinute = picked.hour * 60 + picked.minute);
    }
  }

  Future<void> _save() async {
    final hours = parseHours(_hours.text);
    if (hours == null || hours <= 0 || hours > 24) {
      setState(() => _error = 'Enter the hours you worked, e.g. 7.5 or 7:30.');
      return;
    }
    final window = entryWindow(date: _date, startMinute: _start, hours: hours);
    if (window == null) {
      setState(
        () => _error =
            'Starting at ${_time(_start)}, ${_formatHours(hours)}h runs past '
            'midnight. Choose an earlier start time.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repository = ref.read(timeEntryRepositoryProvider);
      final description = _description.text.trim();
      final existing = widget.entry;
      if (existing == null) {
        await repository.createTimeEntry(
          assignmentId: _assignmentId,
          startedAt: window.start,
          endedAt: window.end,
          description: description,
          type: _type,
        );
      } else {
        await repository.updateTimeEntry(
          TimeEntry(
            id: existing.id,
            assignmentId: _assignmentId,
            startedAt: window.start,
            endedAt: window.end,
            description: description.isEmpty ? null : description,
            type: _type,
            createdAt: existing.createdAt,
            updatedAt: DateTime.now(),
          ),
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save: $error';
        });
      }
    }
  }

  Widget _label(String text, {String? hint}) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        if (hint != null) ...[
          const SizedBox(width: 8),
          Text(hint, style: TextStyle(fontSize: 11, color: _subtle)),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Keep defaults (templates, other entries) current while open.
    ref.watch(templatesProvider);
    ref.watch(weekdayDefaultsProvider);
    ref.watch(timeEntriesProvider);
    final projects = {
      for (final p in ref.watch(projectsProvider).valueOrNull ?? <Project>[])
        p.id: p,
    };
    final clients = {
      for (final c in ref.watch(workClientsProvider).valueOrNull ?? <Client>[])
        c.id: c,
    };
    final templates =
        ref.watch(templatesProvider).valueOrNull ?? const <TimeEntryTemplate>[];
    final assignment = widget.assignments.firstWhere(
      (a) => a.id == _assignmentId,
    );
    final project = projects[assignment.projectId];
    final client = clients[project?.clientId];
    final hours = parseHours(_hours.text);
    final window = hours == null
        ? null
        : entryWindow(date: _date, startMinute: _start, hours: hours);

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor: themed(Colors.white),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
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
                          'TIME ENTRY',
                          style: TextStyle(
                            fontSize: 9,
                            letterSpacing: 1.1,
                            fontWeight: FontWeight.w700,
                            color: _subtle,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _editing ? 'Edit time entry' : 'Log your hours',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w500,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Capture what you worked on. You can add more than '
                          'one entry per day.',
                          style: TextStyle(fontSize: 12, color: _muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close dialog',
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    icon: Icon(Icons.close, size: 20, color: _muted),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _label('Date'),
                        InkWell(
                          onTap: _pickDate,
                          borderRadius: BorderRadius.circular(8),
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              isDense: true,
                              suffixIcon: Icon(
                                Icons.calendar_today_outlined,
                                size: 16,
                              ),
                            ),
                            child: Text(
                              DateFormat.yMMMEd().format(_date),
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _label('Hours'),
                        TextField(
                          controller: _hours,
                          autofocus: !_editing,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.,:]'),
                            ),
                          ],
                          style: const TextStyle(fontSize: 13),
                          decoration: const InputDecoration(
                            isDense: true,
                            suffixText: 'h',
                          ),
                          onChanged: (_) => setState(() => _error = null),
                          onSubmitted: (_) => _save(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.schedule, size: 14, color: _subtle),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      window == null
                          ? 'Starts at ${_time(_start)}'
                          : 'Logged as ${_time(_start)} – '
                                '${window.end.day != _date.day ? '24:00' : _time(window.end.hour * 60 + window.end.minute)}',
                      style: TextStyle(fontSize: 11, color: _muted),
                    ),
                  ),
                  TextButton(
                    onPressed: _pickStart,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      textStyle: const TextStyle(fontSize: 11),
                    ),
                    child: const Text('Change start time'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _label('Assignment'),
              DropdownButtonFormField<String>(
                initialValue: _assignmentId,
                isExpanded: true,
                isDense: true,
                style: TextStyle(fontSize: 13, color: _ink),
                items: [
                  for (final a in widget.assignments)
                    DropdownMenuItem(
                      value: a.id,
                      child: Text(
                        a.isArchived ? '${a.name} (archived)' : a.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _assignmentId = value);
                },
              ),
              const SizedBox(height: 6),
              Text(
                [
                  if (client != null) 'Client: ${client.name}',
                  if (project != null) 'Project: ${project.name}',
                ].join(' · ').ifEmpty('Client is assigned automatically'),
                style: TextStyle(fontSize: 10, color: _subtle),
              ),
              const SizedBox(height: 16),
              _label('Entry type'),
              DropdownButtonFormField<TimeEntryType>(
                initialValue: _type,
                isExpanded: true,
                isDense: true,
                style: TextStyle(fontSize: 13, color: _ink),
                items: [
                  for (final type in TimeEntryType.values)
                    DropdownMenuItem(value: type, child: Text(type.label)),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _type = value);
                },
              ),
              const SizedBox(height: 16),
              _label('Description', hint: 'Optional'),
              TextField(
                controller: _description,
                minLines: 3,
                maxLines: 5,
                style: const TextStyle(fontSize: 13),
                decoration: const InputDecoration(
                  hintText: 'What did you work on?',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(fontSize: 12, color: _danger)),
              ],
              const SizedBox(height: 18),
              Divider(height: 1, color: _border),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 10,
                children: [
                  PopupMenuButton<TimeEntryTemplate>(
                    tooltip: 'Fill in from a template',
                    enabled: templates.isNotEmpty && !_saving,
                    onSelected: _applyTemplate,
                    itemBuilder: (_) => [
                      for (final template in templates)
                        PopupMenuItem(
                          value: template,
                          child: Text(
                            '${template.name} · ${template.timeRange}',
                          ),
                        ),
                    ],
                    child: IgnorePointer(
                      child: OutlinedButton.icon(
                        onPressed: templates.isEmpty ? null : () {},
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _ink,
                          side: BorderSide(color: _border),
                        ),
                        icon: const Icon(Icons.bolt_outlined, size: 16),
                        label: const Text('Use template'),
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                      FilledButton.icon(
                        onPressed: _saving ? null : _save,
                        style: FilledButton.styleFrom(backgroundColor: _purple),
                        icon: _saving
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check, size: 16),
                        label: const Text('Save entry'),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
