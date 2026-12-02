import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/application/settings_providers.dart';
import '../../settings/domain/user_settings.dart';
import '../application/budget_providers.dart';
import '../domain/budget.dart';
import '../domain/expense.dart';
import '../domain/expense_email_template.dart';
import '../domain/money.dart';
import 'budget_dialog.dart';
import '../../../core/theme/tempo_palette.dart';

Color get _ink => themed(const Color(0xFF292D3D));
Color get _muted => themed(const Color(0xFF858A9A));
Color get _border => themed(const Color(0xFFE9EAF0));
Color get _purple => themed(const Color(0xFF5A4BE5));

/// Settings → Budgets: the budgets with this year's amount, to add, edit
/// and archive. Changes save straight away.
class BudgetSettings extends ConsumerWidget {
  const BudgetSettings({super.key});

  Future<void> _setArchived(
    BuildContext context,
    WidgetRef ref,
    Budget budget,
    bool archived,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(budgetRepositoryProvider)
          .setArchived(budget, archived: archived);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            archived
                ? '${budget.name} archived. Its expenses are kept.'
                : '${budget.name} restored.',
          ),
        ),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budgetsAsync = ref.watch(budgetsProvider);
    final budgets = budgetsAsync.valueOrNull ?? const <Budget>[];
    final active = budgets.where((b) => !b.isArchived).toList();
    final archived = budgets.where((b) => b.isArchived).toList();
    final year = DateTime.now().year;

    Widget row(Budget budget) {
      final amount = budget.amountFor(year);
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: _border)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    budget.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: budget.isArchived ? _muted : _ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      !budget.hasLimit
                          ? 'No limit'
                          : amount == null
                          ? 'No amount set'
                          : '${formatEuros(amount)} in $year',
                      ?budget.description,
                    ].join(' · '),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: _muted),
                  ),
                ],
              ),
            ),
            if (!budget.isArchived)
              IconButton(
                tooltip: 'Edit ${budget.name}',
                visualDensity: VisualDensity.compact,
                onPressed: () => showBudgetDialog(context, budget: budget),
                icon: Icon(Icons.edit_outlined, size: 18, color: _muted),
              ),
            TextButton(
              onPressed: () =>
                  _setArchived(context, ref, budget, !budget.isArchived),
              style: TextButton.styleFrom(foregroundColor: _muted),
              child: Text(budget.isArchived ? 'Restore' : 'Archive'),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        if (budgetsAsync.hasError)
          Text(
            'Could not load budgets: ${budgetsAsync.error}',
            style: TextStyle(fontSize: 12, color: _muted),
          )
        else if (active.isEmpty && budgetsAsync.hasValue)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No budgets yet. Add one for each budget you spend from, such '
              'as R&D or working from home.',
              style: TextStyle(fontSize: 12, color: _muted),
            ),
          ),
        for (final budget in active) row(budget),
        const SizedBox(height: 8),
        const _ExpenseEmailField(),
        const _EmailTemplateEditor(),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () => showBudgetDialog(context),
            icon: const Icon(Icons.add, size: 17),
            label: const Text('Add budget'),
          ),
        ),
        if (archived.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            'Archived',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _purple,
            ),
          ),
          for (final budget in archived) row(budget),
        ],
      ],
    );
  }
}

/// "Send expenses to": the address expenses are emailed to, with their
/// receipt, from the user's Gmail. Saves straight away.
class _ExpenseEmailField extends ConsumerStatefulWidget {
  const _ExpenseEmailField();

  @override
  ConsumerState<_ExpenseEmailField> createState() => _ExpenseEmailFieldState();
}

class _ExpenseEmailFieldState extends ConsumerState<_ExpenseEmailField> {
  final _controller = TextEditingController();
  bool _loaded = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save(UserSettings settings) async {
    final value = _controller.text.trim();
    if (value.isNotEmpty && !isValidEmail(value)) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(settingsRepositoryProvider)
          .saveSettings(
            settings.copyWith(expenseEmail: value.isEmpty ? null : value),
          );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            value.isEmpty
                ? 'Expenses won\'t be emailed.'
                : 'Expenses will be emailed to $value.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(settingsStreamProvider);
    final settings = ref.watch(settingsProvider);
    if (!_loaded && settingsAsync.hasValue) {
      _loaded = true;
      _controller.text = settings.expenseEmail ?? '';
    }
    final changed = _controller.text.trim() != (settings.expenseEmail ?? '');
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Send expenses to',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Expenses are emailed here with their receipt, from your Gmail, '
            'after you confirm.',
            style: TextStyle(fontSize: 11, color: _muted),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  enabled: settingsAsync.hasValue && !_saving,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: InputDecoration(
                    hintText: 'e.g. finance@company.com',
                    isDense: true,
                    errorText: _error,
                  ),
                  onChanged: (_) => setState(() => _error = null),
                  onSubmitted: (_) => _save(settings),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: changed && !_saving ? () => _save(settings) : null,
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The subject and body of expense emails, with placeholders. Saves
/// straight away; an unchanged default is stored as "not set".
class _EmailTemplateEditor extends ConsumerStatefulWidget {
  const _EmailTemplateEditor();

  @override
  ConsumerState<_EmailTemplateEditor> createState() =>
      _EmailTemplateEditorState();
}

class _EmailTemplateEditorState extends ConsumerState<_EmailTemplateEditor> {
  final _subject = TextEditingController();
  final _body = TextEditingController();
  final _subjectFocus = FocusNode();
  final _bodyFocus = FocusNode();

  /// The field placeholders are inserted into (the last one focused).
  late TextEditingController _target = _body;
  bool _loaded = false;
  bool _saving = false;

  static final _sample = Expense(
    id: 'sample',
    budgetId: 'sample',
    date: DateTime(2026, 3, 2),
    amountCents: 24950,
    description: 'Flutter conference ticket',
    receipt: const ExpenseReceipt(
      fileName: 'ticket.pdf',
      storagePath: '',
      contentType: 'application/pdf',
      size: 0,
    ),
    createdAt: DateTime(2026, 3, 2),
    updatedAt: DateTime(2026, 3, 2),
  );

  @override
  void initState() {
    super.initState();
    _subjectFocus.addListener(() {
      if (_subjectFocus.hasFocus) _target = _subject;
    });
    _bodyFocus.addListener(() {
      if (_bodyFocus.hasFocus) _target = _body;
    });
  }

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    _subjectFocus.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  void _insert(String token) {
    final controller = _target;
    final selection = controller.selection;
    final text = controller.text;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    controller.value = TextEditingValue(
      text: text.replaceRange(start, end, token),
      selection: TextSelection.collapsed(offset: start + token.length),
    );
    (controller == _subject ? _subjectFocus : _bodyFocus).requestFocus();
    setState(() {});
  }

  Future<void> _save(UserSettings settings) async {
    final messenger = ScaffoldMessenger.of(context);
    final subject = _subject.text.trim();
    final body = _body.text.trimRight();
    setState(() => _saving = true);
    try {
      await ref
          .read(settingsRepositoryProvider)
          .saveSettings(
            settings.copyWith(
              expenseEmailSubject:
                  subject.isEmpty ||
                      subject == ExpenseEmailTemplate.defaultSubject
                  ? null
                  : subject,
              expenseEmailBody:
                  body.trim().isEmpty ||
                      body == ExpenseEmailTemplate.defaultBody
                  ? null
                  : body,
            ),
          );
      messenger.showSnackBar(
        const SnackBar(content: Text('Email template saved.')),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('$error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _reset() {
    _subject.text = ExpenseEmailTemplate.defaultSubject;
    _body.text = ExpenseEmailTemplate.defaultBody;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(settingsStreamProvider);
    final settings = ref.watch(settingsProvider);
    final savedSubject =
        settings.expenseEmailSubject ?? ExpenseEmailTemplate.defaultSubject;
    final savedBody =
        settings.expenseEmailBody ?? ExpenseEmailTemplate.defaultBody;
    if (!_loaded && settingsAsync.hasValue) {
      _loaded = true;
      _subject.text = savedSubject;
      _body.text = savedBody;
    }
    final template = ExpenseEmailTemplate(
      subject: _subject.text,
      body: _body.text,
    );
    final changed =
        _subject.text.trim() != savedSubject ||
        _body.text.trimRight() != savedBody;
    final unknown = {
      ...ExpenseEmailTemplate.unknownIn(_subject.text),
      ...ExpenseEmailTemplate.unknownIn(_body.text),
    };
    final enabled = settingsAsync.hasValue && !_saving;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Email template',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Used for every expense email. Placeholders are filled in per '
            'expense; tap one to insert it.',
            style: TextStyle(fontSize: 11, color: _muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final placeholder in ExpenseEmailTemplate.placeholders)
                Tooltip(
                  message: placeholder.description,
                  child: ActionChip(
                    label: Text(
                      placeholder.token,
                      style: const TextStyle(fontSize: 11),
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: enabled
                        ? () => _insert(placeholder.token)
                        : null,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _subject,
            focusNode: _subjectFocus,
            enabled: enabled,
            decoration: const InputDecoration(labelText: 'Subject'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _body,
            focusNode: _bodyFocus,
            enabled: enabled,
            minLines: 6,
            maxLines: 14,
            keyboardType: TextInputType.multiline,
            decoration: const InputDecoration(
              labelText: 'Message',
              alignLabelWithHint: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (unknown.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Unknown placeholder${unknown.length == 1 ? '' : 's'}: '
              '${unknown.join(', ')}. ${unknown.length == 1 ? 'It is' : 'They are'} '
              'sent as typed.',
              style: TextStyle(
                fontSize: 11,
                color: themed(const Color(0xFFC8742A)),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: themed(const Color(0xFFF7F8FC)),
              border: Border.all(color: _border),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Preview',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _muted,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  template.subjectFor(_sample, 'R&D'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  template.bodyFor(_sample, 'R&D'),
                  style: TextStyle(fontSize: 12, color: _ink),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              TextButton(
                onPressed: enabled && !template.isDefault ? _reset : null,
                child: const Text('Reset to default'),
              ),
              FilledButton(
                onPressed: enabled && changed ? () => _save(settings) : null,
                child: const Text('Save template'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
