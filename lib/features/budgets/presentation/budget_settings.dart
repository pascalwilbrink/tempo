import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
                      amount == null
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
