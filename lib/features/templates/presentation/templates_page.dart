import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/application/settings_providers.dart';
import '../../time_tracking/domain/time_entry.dart';
import '../../work/application/work_providers.dart';
import '../../work/domain/assignment.dart';
import '../application/template_providers.dart';
import '../domain/template_application.dart';
import '../domain/time_entry_template.dart';
import 'apply_template.dart';
import '../../../core/theme/tempo_palette.dart';

Color get _ink => themed(const Color(0xFF292D3D));
Color get _muted => themed(const Color(0xFF858A9A));
Color get _subtle => themed(const Color(0xFFA0A4B1));
Color get _purple => themed(const Color(0xFF5A4BE5));
Color get _border => themed(const Color(0xFFE9EAF0));

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Icon tile colors per entry type: (background, icon).
(Color, Color) _typeTint(TimeEntryType type) => switch (type) {
  TimeEntryType.worked => (themed(const Color(0xFFF0EEFF)), _purple),
  TimeEntryType.overtime => (
    themed(const Color(0xFFFFF4E8)),
    themed(const Color(0xFFC8742A)),
  ),
  TimeEntryType.training => (
    themed(const Color(0xFFEAF6EF)),
    themed(const Color(0xFF2E8A5A)),
  ),
  TimeEntryType.pto || TimeEntryType.publicHoliday || TimeEntryType.sickLeave =>
    (themed(const Color(0xFFEEF3FE)), themed(const Color(0xFF4C6FD8))),
  _ => (themed(const Color(0xFFF2F3F6)), _muted),
};

String _hours(Duration duration) {
  final hours = duration.inMinutes / 60;
  return '${hours.toStringAsFixed(hours % 1 == 0 ? 0 : 1)}h';
}

class TemplatesPage extends ConsumerStatefulWidget {
  const TemplatesPage({super.key});

  @override
  ConsumerState<TemplatesPage> createState() => _TemplatesPageState();
}

class _TemplatesPageState extends ConsumerState<TemplatesPage> {
  /// Unsaved weekday changes: weekday → template id (null clears it).
  final Map<int, String?> _draftDefaults = {};
  bool _saving = false;

  List<Assignment> _assignmentsFor(TimeEntryTemplate? template) =>
      (ref.read(assignmentsProvider).valueOrNull ?? const <Assignment>[])
          .where((a) => !a.isArchived || a.id == template?.assignmentId)
          .toList();

  Future<void> _create() async {
    final result = await showDialog<TimeEntryTemplate>(
      context: context,
      builder: (_) => _TemplateDialog(assignments: _assignmentsFor(null)),
    );
    if (result == null || !mounted) return;
    await ref
        .read(templateRepositoryProvider)
        .createTemplate(
          name: result.name,
          startMinute: result.startMinute,
          endMinute: result.endMinute,
          notes: result.notes,
          type: result.type.storageValue,
          assignmentId: result.assignmentId,
        );
  }

  Future<void> _edit(TimeEntryTemplate template) async {
    final result = await showDialog<TimeEntryTemplate>(
      context: context,
      builder: (_) => _TemplateDialog(
        template: template,
        assignments: _assignmentsFor(template),
      ),
    );
    if (result == null || !mounted) return;
    await ref.read(templateRepositoryProvider).updateTemplate(result);
  }

  Future<void> _delete(TimeEntryTemplate template) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete template?'),
        content: Text(
          '“${template.name}” will be permanently deleted. Any weekday '
          'defaults using it will be cleared.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: themed(const Color(0xFFCE5252)),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref.read(templateRepositoryProvider).deleteTemplate(template.id);
      setState(() => _draftDefaults.removeWhere((_, id) => id == template.id));
    }
  }

  Future<void> _saveDefaults() async {
    setState(() => _saving = true);
    try {
      final repository = ref.read(templateRepositoryProvider);
      for (final MapEntry(key: weekday, value: id) in _draftDefaults.entries) {
        await repository.setWeekdayDefault(weekday, id);
      }
      if (!mounted) return;
      setState(_draftDefaults.clear);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Weekday defaults saved.')));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save defaults: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final templatesAsync = ref.watch(templatesProvider);
    final saved = ref.watch(weekdayDefaultsProvider).valueOrNull ?? const {};
    final assignments =
        ref.watch(assignmentsProvider).valueOrNull ?? const <Assignment>[];
    final assignmentNames = {for (final a in assignments) a.id: a.name};
    final workingDays = ref.watch(settingsProvider).workingDays;
    final templates = templatesAsync.valueOrNull ?? const <TimeEntryTemplate>[];
    final defaults = {...saved, ..._draftDefaults}
      ..removeWhere((_, id) => id == null);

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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Start with a template to register time in seconds.',
                        style: TextStyle(fontSize: 12, color: _muted),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _create,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Create template'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (templatesAsync.isLoading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (templatesAsync.hasError)
                  Text(
                    'Could not load templates: ${templatesAsync.error}',
                    style: TextStyle(color: _muted),
                  )
                else if (templates.isEmpty)
                  _EmptyState(onCreate: _create)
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
                          for (final template in templates)
                            SizedBox(
                              width: width,
                              child: _TemplateCard(
                                template: template,
                                defaultDays: {
                                  for (final MapEntry(:key, :value)
                                      in saved.entries)
                                    if (value == template.id) key,
                                },
                                assignmentName:
                                    assignmentNames[template.assignmentId],
                                onApply: () =>
                                    applyTemplateToday(context, ref, template),
                                onEdit: () => _edit(template),
                                onDelete: () => _delete(template),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                const SizedBox(height: 16),
                _WeekdayDefaults(
                  weekdays: [
                    for (var day = 1; day <= 7; day++)
                      if (workingDays.contains(day) || saved[day] != null) day,
                  ],
                  templates: templates,
                  values: defaults.cast<int, String>(),
                  dirty: _draftDefaults.isNotEmpty,
                  saving: _saving,
                  onChanged: (weekday, id) => setState(() {
                    if (id == saved[weekday]) {
                      _draftDefaults.remove(weekday);
                    } else {
                      _draftDefaults[weekday] = id;
                    }
                  }),
                  onSave: _saveDefaults,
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
        'WORKSPACE  /  TEMPLATES',
        style: TextStyle(
          fontSize: 10,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: _subtle,
        ),
      ),
      SizedBox(height: 14),
      Text(
        'Templates',
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.7,
          color: _ink,
        ),
      ),
      SizedBox(height: 6),
      Text(
        'Your most common workdays, ready in one click.',
        style: TextStyle(fontSize: 13, color: _muted),
      ),
    ],
  );
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({
    required this.template,
    required this.defaultDays,
    required this.assignmentName,
    required this.onApply,
    required this.onEdit,
    required this.onDelete,
  });

  final TimeEntryTemplate template;
  final Set<int> defaultDays;
  final String? assignmentName;
  final VoidCallback onApply;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final (tint, iconColor) = _typeTint(template.type);
    final tag = defaultDays.isEmpty
        ? template.type.label
        : 'Default · ${formatWeekdays(defaultDays)}';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 6, 16),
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
                  color: tint,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(Icons.schedule, size: 18, color: iconColor),
              ),
              const Spacer(),
              PopupMenuButton<String>(
                tooltip: 'More',
                icon: Icon(Icons.more_horiz, size: 18, color: _muted),
                onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 14),
                Text(
                  tag.toUpperCase(),
                  style: TextStyle(
                    fontSize: 9,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w700,
                    color: _subtle,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  template.name,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 30,
                  child: Text(
                    template.notes ?? template.timeRange,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: _muted),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(Icons.schedule, size: 14, color: _muted),
                    const SizedBox(width: 4),
                    Text(
                      _hours(template.duration),
                      style: TextStyle(fontSize: 10, color: _muted),
                    ),
                    const SizedBox(width: 12),
                    Icon(Icons.work_outline, size: 14, color: _muted),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        assignmentName ?? 'Choose when applying',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, color: _muted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: onApply,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _ink,
                    side: BorderSide(color: _border),
                    minimumSize: const Size(0, 36),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text(
                    'Apply today',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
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

class _WeekdayDefaults extends StatelessWidget {
  const _WeekdayDefaults({
    required this.weekdays,
    required this.templates,
    required this.values,
    required this.dirty,
    required this.saving,
    required this.onChanged,
    required this.onSave,
  });

  final List<int> weekdays;
  final List<TimeEntryTemplate> templates;
  final Map<int, String> values;
  final bool dirty;
  final bool saving;
  final void Function(int weekday, String? templateId) onChanged;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) => Container(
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Default templates by weekday',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Automatically choose your go-to setup for each working '
                    'day',
                    style: TextStyle(fontSize: 11, color: _muted),
                  ),
                ],
              ),
            ),
            OutlinedButton(
              onPressed: dirty && !saving ? onSave : null,
              style: OutlinedButton.styleFrom(
                foregroundColor: _ink,
                side: BorderSide(color: _border),
              ),
              child: Text(saving ? 'Saving…' : 'Save changes'),
            ),
          ],
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = (constraints.maxWidth / 190).floor().clamp(1, 7);
            const gap = 12.0;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: 14,
              children: [
                for (final weekday in weekdays)
                  SizedBox(
                    width: width,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _weekdayNames[weekday - 1],
                          style: TextStyle(fontSize: 11, color: _muted),
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String?>(
                          key: ValueKey('$weekday-${values[weekday]}'),
                          initialValue:
                              templates.any((t) => t.id == values[weekday])
                              ? values[weekday]
                              : null,
                          isExpanded: true,
                          isDense: true,
                          style: TextStyle(fontSize: 12, color: _ink),
                          items: [
                            const DropdownMenuItem(
                              value: null,
                              child: Text('None'),
                            ),
                            for (final template in templates)
                              DropdownMenuItem(
                                value: template.id,
                                child: Text(
                                  template.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (value) => onChanged(weekday, value),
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

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
    decoration: BoxDecoration(
      color: themed(Colors.white),
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      children: [
        Icon(
          Icons.bolt_outlined,
          size: 34,
          color: themed(const Color(0xFFB3AEDF)),
        ),
        const SizedBox(height: 10),
        Text(
          'No templates yet',
          style: TextStyle(fontWeight: FontWeight.w700, color: _ink),
        ),
        const SizedBox(height: 5),
        Text(
          'Save your usual workday once, then log it with one click.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: _muted),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: onCreate,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Create template'),
        ),
      ],
    ),
  );
}

class _TemplateDialog extends StatefulWidget {
  const _TemplateDialog({this.template, required this.assignments});
  final TimeEntryTemplate? template;

  /// Active assignments, plus the template's own if it is archived.
  final List<Assignment> assignments;

  @override
  State<_TemplateDialog> createState() => _TemplateDialogState();
}

class _TemplateDialogState extends State<_TemplateDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _notesController;
  late TimeOfDay _start;
  late TimeOfDay _end;
  late TimeEntryType _type;
  String? _assignmentId;

  @override
  void initState() {
    super.initState();
    final template = widget.template;
    _nameController = TextEditingController(text: template?.name ?? '');
    _notesController = TextEditingController(text: template?.notes ?? '');
    _start = _timeOfDay(template?.startMinute ?? 9 * 60);
    _end = _timeOfDay(template?.endMinute ?? 17 * 60);
    _type = template?.type ?? TimeEntryType.worked;
    _assignmentId =
        widget.assignments.any((a) => a.id == template?.assignmentId)
        ? template!.assignmentId
        : (widget.assignments.length == 1
              ? widget.assignments.single.id
              : null);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  TimeOfDay _timeOfDay(int minute) =>
      TimeOfDay(hour: minute ~/ 60, minute: minute % 60);
  int _minutes(TimeOfDay time) => time.hour * 60 + time.minute;

  Future<void> _pickTime({required bool start}) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: start ? _start : _end,
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (start) {
        _start = selected;
      } else {
        _end = selected;
      }
    });
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    if (_minutes(_end) <= _minutes(_start)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('End time must be after start time.')),
      );
      return;
    }
    Navigator.pop(
      context,
      TimeEntryTemplate(
        id: widget.template?.id ?? '',
        name: _nameController.text.trim(),
        startMinute: _minutes(_start),
        endMinute: _minutes(_end),
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
        type: _type,
        assignmentId: _assignmentId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.template == null ? 'Create template' : 'Edit template'),
    content: SizedBox(
      width: 440,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _nameController,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Template name'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a name.'
                    : null,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _TimePickerField(
                      label: 'Start time',
                      value: _start.format(context),
                      onTap: () => _pickTime(start: true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _TimePickerField(
                      label: 'End time',
                      value: _end.format(context),
                      onTap: () => _pickTime(start: false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<TimeEntryType>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: [
                  for (final type in TimeEntryType.values)
                    DropdownMenuItem(value: type, child: Text(type.label)),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _type = value);
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String?>(
                initialValue: _assignmentId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Assignment',
                  helperText: 'Hours are logged here when you apply it',
                ),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Ask when applying'),
                  ),
                  for (final assignment in widget.assignments)
                    DropdownMenuItem(
                      value: assignment.id,
                      child: Text(assignment.name),
                    ),
                ],
                onChanged: (value) => setState(() => _assignmentId = value),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _notesController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  helperText: 'Shown on the card and added to the time entry',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save template')),
    ],
  );
}

class _TimePickerField extends StatelessWidget {
  const _TimePickerField({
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
        suffixIcon: const Icon(Icons.access_time, size: 18),
      ),
      child: Text(value),
    ),
  );
}
