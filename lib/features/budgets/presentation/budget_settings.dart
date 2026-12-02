import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/application/settings_providers.dart';
import '../../settings/domain/user_settings.dart';
import '../application/budget_providers.dart';
import '../domain/budget.dart';
import '../domain/money.dart';
import 'budget_dialog.dart';

const _ink = Color(0xFF292D3D);
const _muted = Color(0xFF858A9A);
const _border = Color(0xFFE9EAF0);
const _purple = Color(0xFF5A4BE5);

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
        decoration: const BoxDecoration(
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
                    style: const TextStyle(fontSize: 11, color: _muted),
                  ),
                ],
              ),
            ),
            if (!budget.isArchived)
              IconButton(
                tooltip: 'Edit ${budget.name}',
                visualDensity: VisualDensity.compact,
                onPressed: () => showBudgetDialog(context, budget: budget),
                icon: const Icon(Icons.edit_outlined, size: 18, color: _muted),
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
            style: const TextStyle(fontSize: 12, color: _muted),
          )
        else if (active.isEmpty && budgetsAsync.hasValue)
          const Padding(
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
          const Text(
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
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Send expenses to',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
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
