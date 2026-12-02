import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../reports/presentation/reports_page.dart';
import '../application/budget_providers.dart';
import '../domain/budget.dart';
import '../domain/budget_balance.dart';
import '../domain/expense.dart';
import '../domain/money.dart';
import 'expense_dialog.dart';
import 'send_expense_dialog.dart';
import '../../../core/theme/tempo_palette.dart';

Color get _ink => themed(const Color(0xFF292D3D));
Color get _muted => themed(const Color(0xFF858A9A));
Color get _border => themed(const Color(0xFFE9EAF0));
Color get _purple => themed(const Color(0xFF5A4BE5));
Color get _danger => themed(const Color(0xFFCE5252));
Color get _dangerTint => themed(const Color(0xFFFCEDED));
Color get _warning => themed(const Color(0xFFC8742A));
Color get _track => themed(const Color(0xFFEAEAF2));
Color get _sent => themed(const Color(0xFF2E8A5A));

/// `/budgets`: what's left in each yearly budget, and the year's expenses.
class BudgetsPage extends ConsumerStatefulWidget {
  const BudgetsPage({super.key});

  @override
  ConsumerState<BudgetsPage> createState() => _BudgetsPageState();
}

class _BudgetsPageState extends ConsumerState<BudgetsPage> {
  int _year = DateTime.now().year;

  /// Shows only this budget's expenses; null shows all.
  String? _budgetFilter;

  Future<void> _download(ExpenseReceipt receipt) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await ref
          .read(budgetRepositoryProvider)
          .downloadReceipt(receipt);
      await ref.read(reportFileSaverProvider)(receipt.fileName, bytes);
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not download the receipt: $error')),
      );
    }
  }

  Future<void> _delete(Expense expense) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete expense?'),
        content: Text(
          '${expense.description} · ${formatEuros(expense.amountCents)}'
          '${expense.receipt == null ? '' : '\nIts receipt is deleted too.'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: _danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(budgetRepositoryProvider).deleteExpense(expense);
      messenger.showSnackBar(const SnackBar(content: Text('Expense deleted.')));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final budgetsAsync = ref.watch(budgetsProvider);
    final expensesAsync = ref.watch(expensesProvider(_year));
    final budgets = budgetsAsync.valueOrNull ?? const <Budget>[];
    final expenses = expensesAsync.valueOrNull ?? const <Expense>[];
    final error = budgetsAsync.error ?? expensesAsync.error;
    final loading = budgetsAsync.isLoading || expensesAsync.isLoading;

    // Active budgets, plus archived ones that have expenses this year.
    final shown = [
      for (final budget in budgets)
        if (!budget.isArchived || expenses.any((e) => e.budgetId == budget.id))
          budget,
    ];
    final balances = [
      for (final budget in shown)
        BudgetBalance.compute(budget: budget, year: _year, expenses: expenses),
    ];
    final budgetById = {for (final budget in budgets) budget.id: budget};
    final listed = _budgetFilter == null
        ? expenses
        : expenses.where((e) => e.budgetId == _budgetFilter).toList();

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
                  onYear: (year) => setState(() => _year = year),
                  onAdd: budgets.any((b) => !b.isArchived)
                      ? () =>
                            showExpenseDialog(context, budgetId: _budgetFilter)
                      : null,
                ),
                const SizedBox(height: 20),
                if (error != null)
                  _Card(
                    child: Text(
                      'Could not load budgets: $error',
                      style: TextStyle(color: _muted),
                    ),
                  )
                else if (loading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (shown.isEmpty)
                  const _NoBudgets()
                else ...[
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 760 ? 2 : 1;
                      const gap = 16.0;
                      final width =
                          (constraints.maxWidth - gap * (columns - 1)) /
                          columns;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final balance in balances)
                            SizedBox(
                              width: width,
                              child: _BudgetCard(
                                balance: balance,
                                selected: _budgetFilter == balance.budget.id,
                                onTap: () => setState(
                                  () => _budgetFilter =
                                      _budgetFilter == balance.budget.id
                                      ? null
                                      : balance.budget.id,
                                ),
                                onAdd: balance.budget.isArchived
                                    ? null
                                    : () => showExpenseDialog(
                                        context,
                                        budgetId: balance.budget.id,
                                      ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  _Card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _budgetFilter == null
                                    ? 'Expenses in $_year'
                                    : '${budgetById[_budgetFilter]?.name} '
                                          'expenses in $_year',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                            ),
                            if (_budgetFilter != null)
                              TextButton(
                                onPressed: () =>
                                    setState(() => _budgetFilter = null),
                                child: const Text('Show all'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (listed.isEmpty)
                          Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Text(
                              'No expenses yet.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, color: _muted),
                            ),
                          )
                        else
                          for (final expense in listed)
                            _ExpenseRow(
                              expense: expense,
                              budgetName:
                                  budgetById[expense.budgetId]?.name ??
                                  'Unknown budget',
                              onEdit: () =>
                                  showExpenseDialog(context, expense: expense),
                              onDelete: () => _delete(expense),
                              onSend: expense.receipt == null
                                  ? null
                                  : () => showSendExpenseDialog(
                                      context,
                                      expense: expense,
                                      budgetName:
                                          budgetById[expense.budgetId]?.name ??
                                          'Budget',
                                    ),
                              onDownload: expense.receipt == null
                                  ? null
                                  : () => _download(expense.receipt!),
                            ),
                      ],
                    ),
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
  const _Header({required this.year, required this.onYear, this.onAdd});

  final int year;
  final ValueChanged<int> onYear;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Budgets',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: _ink,
          ),
        ),
        SizedBox(height: 4),
        Text(
          'What you spend from your yearly budgets.',
          style: TextStyle(fontSize: 12, color: _muted),
        ),
      ],
    );
    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Previous year',
              onPressed: () => onYear(year - 1),
              icon: Icon(Icons.chevron_left, color: _muted),
            ),
            Text(
              '$year',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            IconButton(
              tooltip: 'Next year',
              onPressed: () => onYear(year + 1),
              icon: Icon(Icons.chevron_right, color: _muted),
            ),
          ],
        ),
        FilledButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add, size: 17),
          label: const Text('Add expense'),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 600
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [title, const SizedBox(height: 12), actions],
            )
          : Row(
              children: [
                Expanded(child: title),
                actions,
              ],
            ),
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

class _NoBudgets extends StatelessWidget {
  const _NoBudgets();

  @override
  Widget build(BuildContext context) => _Card(
    child: Column(
      children: [
        Icon(Icons.account_balance_wallet_outlined, size: 32, color: _purple),
        const SizedBox(height: 12),
        Text(
          'No budgets yet',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Add your budgets, such as R&D or working from home, in Settings.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: _muted),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => context.go('/settings'),
          child: const Text('Open settings'),
        ),
      ],
    ),
  );
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({
    required this.balance,
    required this.selected,
    required this.onTap,
    this.onAdd,
  });

  final BudgetBalance balance;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final budget = balance.budget;
    final over = balance.isOverBudget;
    final missing = balance.missingReceipts;
    final notSent = balance.notSent;
    return Material(
      color: over ? _dangerTint : themed(Colors.white),
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: over
              ? _danger.withValues(alpha: 0.5)
              : selected
              ? _purple
              : _border,
          width: selected ? 1.5 : 1,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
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
                          budget.isArchived
                              ? '${budget.name} (archived)'
                              : budget.name,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                        if (budget.description != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            budget.description!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: _muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (onAdd != null)
                    IconButton(
                      tooltip: 'Add ${budget.name} expense',
                      visualDensity: VisualDensity.compact,
                      onPressed: onAdd,
                      icon: Icon(Icons.add, size: 18, color: _muted),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 8,
                children: [
                  Text(
                    formatEuros(
                      balance.hasLimit
                          ? balance.remainingCents.abs()
                          : balance.spentCents,
                    ),
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.8,
                      color: over ? _danger : _ink,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Text(
                      over
                          ? 'over budget'
                          : balance.hasLimit
                          ? 'left'
                          : 'spent',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: over ? FontWeight.w700 : FontWeight.w400,
                        color: over ? _danger : _muted,
                      ),
                    ),
                  ),
                ],
              ),
              if (balance.hasLimit) ...[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: balance.spentFraction,
                    minHeight: 6,
                    backgroundColor: _track,
                    color: over ? _danger : _purple,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    balance.hasLimit
                        ? '${formatEuros(balance.spentCents)} spent of '
                              '${formatEuros(balance.amountCents)}'
                        : 'No limit · ${balance.expenses.length} '
                              'expense${balance.expenses.length == 1 ? '' : 's'} '
                              'in ${balance.year}',
                    style: TextStyle(fontSize: 11, color: _muted),
                  ),
                  if (missing > 0)
                    Text(
                      '$missing receipt${missing == 1 ? '' : 's'} missing',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _warning,
                      ),
                    ),
                  if (notSent > 0)
                    Text(
                      '$notSent not sent',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _purple,
                      ),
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

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({
    required this.expense,
    required this.budgetName,
    required this.onEdit,
    required this.onDelete,
    this.onDownload,
    this.onSend,
  });

  final Expense expense;
  final String budgetName;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onDownload;

  /// Emails the expense with its receipt; null without a receipt.
  final VoidCallback? onSend;

  @override
  Widget build(BuildContext context) {
    final receipt = expense.receipt;
    return InkWell(
      onTap: onEdit,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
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
                    expense.description,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text:
                              '${DateFormat('d MMM').format(expense.date)} · '
                              '$budgetName',
                        ),
                        if (receipt == null)
                          TextSpan(
                            text: ' · Receipt missing',
                            style: TextStyle(
                              color: _warning,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        else if (expense.emailedAt != null)
                          TextSpan(
                            text:
                                ' · Emailed '
                                '${DateFormat('d MMM').format(expense.emailedAt!)}',
                            style: TextStyle(color: _sent),
                          )
                        else
                          TextSpan(
                            text: ' · Not sent',
                            style: TextStyle(
                              color: _purple,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: _muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatEuros(expense.amountCents, forceDecimals: true),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            if (onDownload != null)
              IconButton(
                tooltip: 'Download ${receipt!.fileName}',
                visualDensity: VisualDensity.compact,
                onPressed: onDownload,
                icon: const Icon(Icons.receipt_outlined, size: 18),
                color: _muted,
              )
            else
              const SizedBox(width: 40),
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: Icon(Icons.more_horiz, size: 18, color: _muted),
              onSelected: (value) => switch (value) {
                'send' => onSend?.call(),
                'edit' => onEdit(),
                _ => onDelete(),
              },
              itemBuilder: (_) => [
                if (onSend != null)
                  PopupMenuItem(
                    value: 'send',
                    child: Text(
                      expense.emailedAt == null ? 'Send' : 'Send again',
                    ),
                  ),
                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                const PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
