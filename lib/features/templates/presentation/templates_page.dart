import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../time_tracking/domain/time_entry.dart';
import '../application/template_providers.dart';
import '../domain/time_entry_template.dart';

const _ink = Color(0xFF292D3D);
const _muted = Color(0xFF858A9A);
const _purple = Color(0xFF5A4BE5);
const _border = Color(0xFFE9EAF0);

class TemplatesPage extends ConsumerWidget {
  const TemplatesPage({super.key});

  Future<void> _addTemplate(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<TimeEntryTemplate>(
      context: context,
      builder: (_) => const _TemplateDialog(),
    );
    if (result == null || !context.mounted) return;
    await ref
        .read(templateRepositoryProvider)
        .createTemplate(
          name: result.name,
          startMinute: result.startMinute,
          endMinute: result.endMinute,
          notes: result.notes,
          type: result.type.storageValue,
        );
  }

  Future<void> _editTemplate(
    BuildContext context,
    WidgetRef ref,
    TimeEntryTemplate template,
  ) async {
    final result = await showDialog<TimeEntryTemplate>(
      context: context,
      builder: (_) => _TemplateDialog(template: template),
    );
    if (result == null || !context.mounted) return;
    await ref.read(templateRepositoryProvider).updateTemplate(result);
  }

  Future<void> _deleteTemplate(
    BuildContext context,
    WidgetRef ref,
    TimeEntryTemplate template,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete template?'),
        content: Text(
          '“${template.name}” will be permanently deleted. Any weekday defaults using it will be cleared.',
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
    if (confirmed == true && context.mounted) {
      await ref.read(templateRepositoryProvider).deleteTemplate(template.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final templatesAsync = ref.watch(templatesProvider);
    final defaultsAsync = ref.watch(weekdayDefaultsProvider);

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
                LayoutBuilder(
                  builder: (context, constraints) {
                    final title = const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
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
                          'Create reusable time entries and set a default for each weekday.',
                          style: TextStyle(fontSize: 13, color: _muted),
                        ),
                      ],
                    );
                    final action = FilledButton.icon(
                      onPressed: () => _addTemplate(context, ref),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add template'),
                    );
                    if (constraints.maxWidth < 620) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [title, const SizedBox(height: 16), action],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: title),
                        action,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
                _SectionCard(
                  title: 'DEFAULT TEMPLATES BY WEEKDAY',
                  subtitle:
                      'Choose which template should be suggested for each day.',
                  child: templatesAsync.when(
                    loading: () => const _LoadingState(),
                    error: (error, stack) =>
                        Text('Unable to load templates: $error'),
                    data: (templates) => defaultsAsync.when(
                      loading: () => const _LoadingState(),
                      error: (error, stack) =>
                          Text('Unable to load weekday defaults: $error'),
                      data: (defaults) => Column(
                        children: [
                          for (var weekday = 1; weekday <= 7; weekday++)
                            _WeekdayDefaultRow(
                              weekday: weekday,
                              templates: templates,
                              selectedTemplateId: defaults[weekday],
                              onChanged: (templateId) => ref
                                  .read(templateRepositoryProvider)
                                  .setWeekdayDefault(weekday, templateId),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                _SectionCard(
                  title: 'YOUR TEMPLATES',
                  subtitle:
                      'Reusable time-entry details, ready to use when logging time.',
                  trailing: templatesAsync.maybeWhen(
                    data: (templates) => Text(
                      '${templates.length} templates',
                      style: const TextStyle(fontSize: 11, color: _muted),
                    ),
                    orElse: () => const SizedBox.shrink(),
                  ),
                  child: templatesAsync.when(
                    loading: () => const _LoadingState(),
                    error: (error, stack) =>
                        Text('Unable to load templates: $error'),
                    data: (templates) => templates.isEmpty
                        ? const _TemplatesEmptyState()
                        : Column(
                            children: [
                              for (final template in templates)
                                _TemplateTile(
                                  template: template,
                                  onEdit: () =>
                                      _editTemplate(context, ref, template),
                                  onDelete: () =>
                                      _deleteTemplate(context, ref, template),
                                ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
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
                    title,
                    style: const TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.1,
                      fontWeight: FontWeight.w700,
                      color: _muted,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: _muted),
                  ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
        const Divider(height: 26),
        child,
      ],
    ),
  );
}

class _WeekdayDefaultRow extends StatelessWidget {
  const _WeekdayDefaultRow({
    required this.weekday,
    required this.templates,
    required this.selectedTemplateId,
    required this.onChanged,
  });
  final int weekday;
  final List<TimeEntryTemplate> templates;
  final String? selectedTemplateId;
  final ValueChanged<String?> onChanged;

  static const _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        SizedBox(
          width: 112,
          child: Text(
            _days[weekday - 1],
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _ink,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: selectedTemplateId ?? '',
            isExpanded: true,
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem(
                value: '',
                child: Text('No default template'),
              ),
              for (final template in templates)
                DropdownMenuItem(
                  value: template.id,
                  child: Text('${template.name}  ·  ${template.timeRange}'),
                ),
            ],
            onChanged: (value) =>
                onChanged(value == null || value.isEmpty ? null : value),
          ),
        ),
      ],
    ),
  );
}

class _TemplateTile extends StatelessWidget {
  const _TemplateTile({
    required this.template,
    required this.onEdit,
    required this.onDelete,
  });
  final TimeEntryTemplate template;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 13),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Color(0xFFEDEEF3))),
    ),
    child: Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: const Color(0xFFEFEDFF),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.schedule, color: _purple, size: 19),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                template.name,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    template.timeRange,
                    style: const TextStyle(fontSize: 11, color: _muted),
                  ),
                  Text(
                    template.type.label,
                    style: const TextStyle(
                      fontSize: 11,
                      color: _purple,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (template.notes?.isNotEmpty == true)
                    Text(
                      template.notes!,
                      style: const TextStyle(fontSize: 11, color: _muted),
                    ),
                ],
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Edit template',
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined, size: 18, color: _muted),
        ),
        IconButton(
          tooltip: 'Delete template',
          onPressed: onDelete,
          icon: const Icon(Icons.delete_outline, size: 18, color: _muted),
        ),
      ],
    ),
  );
}

class _TemplatesEmptyState extends StatelessWidget {
  const _TemplatesEmptyState();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 30),
    child: Column(
      children: [
        Icon(Icons.bolt_outlined, size: 34, color: Color(0xFFB3AEDF)),
        SizedBox(height: 10),
        Text(
          'No templates yet',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        SizedBox(height: 5),
        Text(
          'Add a template to reuse your usual working hours, notes and time-entry type.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: _muted),
        ),
      ],
    ),
  );
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(24),
    child: Center(child: CircularProgressIndicator()),
  );
}

class _TemplateDialog extends StatefulWidget {
  const _TemplateDialog({this.template});
  final TimeEntryTemplate? template;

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

  @override
  void initState() {
    super.initState();
    final template = widget.template;
    _nameController = TextEditingController(text: template?.name ?? '');
    _notesController = TextEditingController(text: template?.notes ?? '');
    _start = _timeOfDay(template?.startMinute ?? 9 * 60);
    _end = _timeOfDay(template?.endMinute ?? 17 * 60);
    _type = template?.type ?? TimeEntryType.worked;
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.template == null ? 'Add template' : 'Edit template'),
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
              TextFormField(
                controller: _notesController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Notes',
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
