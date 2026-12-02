import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../application/budget_providers.dart';
import '../domain/budget.dart';
import '../domain/budget_balance.dart';
import '../domain/expense.dart';
import '../domain/money.dart';
import 'send_expense_dialog.dart';
import '../../../core/theme/tempo_palette.dart';

Color get _muted => themed(const Color(0xFF858A9A));
Color get _danger => themed(const Color(0xFFCE5252));

/// Adds an expense, or edits [expense]. The receipt is optional and can be
/// added, replaced or removed here. When a receipt was just attached, asks
/// whether to email the expense now.
Future<void> showExpenseDialog(
  BuildContext context, {
  Expense? expense,
  String? budgetId,
}) async {
  final saved = await showDialog<SavedExpense>(
    context: context,
    barrierDismissible: false,
    builder: (_) => ExpenseDialog(expense: expense, budgetId: budgetId),
  );
  if (saved == null || !saved.receiptAdded || !context.mounted) return;
  await showSendExpenseDialog(
    context,
    expense: saved.expense,
    budgetName: saved.budgetName,
  );
}

/// What the expense dialog saved.
class SavedExpense {
  const SavedExpense({
    required this.expense,
    required this.budgetName,
    required this.receiptAdded,
  });

  final Expense expense;
  final String budgetName;

  /// A receipt was attached (or replaced) in this edit.
  final bool receiptAdded;
}

class ExpenseDialog extends ConsumerStatefulWidget {
  const ExpenseDialog({super.key, this.expense, this.budgetId});

  final Expense? expense;

  /// Preselected budget for a new expense.
  final String? budgetId;

  @override
  ConsumerState<ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends ConsumerState<ExpenseDialog> {
  late String? _budgetId = widget.expense?.budgetId ?? widget.budgetId;
  late DateTime _date = widget.expense?.date ?? _today();
  late final _amount = TextEditingController(
    text: widget.expense == null
        ? ''
        : (widget.expense!.amountCents / 100).toStringAsFixed(2),
  );
  late final _description = TextEditingController(
    text: widget.expense?.description,
  );

  /// A newly picked receipt, uploaded on save.
  PickedReceipt? _newReceipt;

  /// The existing receipt is removed on save.
  bool _removeReceipt = false;
  bool _saving = false;
  String? _error;

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(_date.year - 3),
      lastDate: DateTime(_today().year + 1, 12, 31),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickReceipt(ReceiptSource source) async {
    try {
      final picked = await ref.read(receiptPickerProvider)(source);
      if (picked == null || !mounted) return;
      if (receiptContentType(picked.name) == null) {
        setState(() => _error = 'Use a PDF or an image as the receipt.');
        return;
      }
      if (picked.bytes.length > maxReceiptBytes) {
        setState(() => _error = 'Receipts can be at most 10 MB.');
        return;
      }
      setState(() {
        _newReceipt = picked;
        _removeReceipt = false;
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not add the receipt: $error');
    }
  }

  Future<void> _save() async {
    final budgetId = _budgetId;
    final cents = parseEuros(_amount.text);
    if (budgetId == null) {
      setState(() => _error = 'Choose a budget.');
      return;
    }
    if (cents == null || cents <= 0) {
      setState(() => _error = 'Enter the amount in euros, e.g. 249.50.');
      return;
    }
    if (_description.text.trim().isEmpty) {
      setState(() => _error = 'Describe what you bought.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repository = ref.read(budgetRepositoryProvider);
    final budgetName =
        (ref.read(budgetsProvider).valueOrNull ?? const [])
            .where((b) => b.id == budgetId)
            .firstOrNull
            ?.name ??
        'Budget';
    final draft = ExpenseDraft(
      budgetId: budgetId,
      date: _date,
      amountCents: cents,
      description: _description.text,
    );
    try {
      final previous = widget.expense;
      final String id;
      if (previous == null) {
        id = await repository.createExpense(draft);
      } else {
        id = previous.id;
        await repository.updateExpense(previous, draft);
      }
      // The expense as saved (what an email would describe).
      var expense = Expense(
        id: id,
        budgetId: budgetId,
        date: _date,
        amountCents: cents,
        description: draft.description.trim(),
        receipt: _removeReceipt ? null : previous?.receipt,
        createdAt: previous?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
        emailedAt: previous?.emailedAt,
        emailedTo: previous?.emailedTo,
      );
      final receipt = _newReceipt;
      if (receipt != null) {
        try {
          final attached = await repository.attachReceipt(
            // The previous receipt (if any) is deleted after the upload.
            previous ?? expense,
            fileName: receipt.name,
            bytes: receipt.bytes,
          );
          expense = expense.copyWith(receipt: attached);
        } catch (error) {
          // The expense is saved; only the receipt failed.
          if (mounted) {
            final messenger = ScaffoldMessenger.of(context);
            Navigator.of(context).pop();
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  'Expense saved, but the receipt could not be uploaded: '
                  '$error',
                ),
              ),
            );
          }
          return;
        }
        if (mounted) {
          Navigator.of(context).pop(
            SavedExpense(
              expense: expense,
              budgetName: budgetName,
              receiptAdded: true,
            ),
          );
        }
        return;
      } else if (_removeReceipt && previous?.receipt != null) {
        await repository.removeReceipt(previous!);
      }
      if (mounted) {
        Navigator.of(context).pop(
          SavedExpense(
            expense: expense,
            budgetName: budgetName,
            receiptAdded: false,
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final expense = widget.expense;
    final budgets = (ref.watch(budgetsProvider).valueOrNull ?? const [])
        .where((b) => !b.isArchived || b.id == expense?.budgetId)
        .toList();
    if (_budgetId == null && budgets.length == 1) _budgetId = budgets.first.id;
    final budget = budgets.where((b) => b.id == _budgetId).firstOrNull;
    final cameraAvailable = ref.watch(receiptCameraAvailableProvider);
    final existingReceipt = _removeReceipt ? null : expense?.receipt;
    final receiptName = _newReceipt?.name ?? existingReceipt?.fileName;

    return AlertDialog(
      title: Text(expense == null ? 'Add expense' : 'Edit expense'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (budgets.isEmpty)
                Text(
                  'Add a budget in Settings → Budgets first.',
                  style: TextStyle(fontSize: 12, color: _muted),
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: _budgetId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Budget'),
                  items: [
                    for (final budget in budgets)
                      DropdownMenuItem(
                        value: budget.id,
                        child: Text(
                          budget.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _budgetId = value),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  hintText: 'e.g. Flutter conference ticket',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _amount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,€ ]')),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Amount',
                        prefixText: '€ ',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: _saving ? null : _pickDate,
                      child: InputDecorator(
                        decoration: const InputDecoration(labelText: 'Date'),
                        child: Text(DateFormat.yMMMd().format(_date)),
                      ),
                    ),
                  ),
                ],
              ),
              if (budget != null) ...[
                const SizedBox(height: 8),
                _BudgetHint(
                  budget: budget,
                  date: _date,
                  amountCents: parseEuros(_amount.text) ?? 0,
                  editing: expense,
                ),
              ],
              const SizedBox(height: 16),
              const Text(
                'Receipt (optional)',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              if (receiptName != null)
                Row(
                  children: [
                    Icon(Icons.attach_file, size: 16, color: _muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        receiptName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => setState(() {
                              _newReceipt = null;
                              _removeReceipt = expense?.receipt != null;
                            }),
                      child: const Text('Remove'),
                    ),
                  ],
                ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _pickReceipt(ReceiptSource.file),
                    icon: const Icon(Icons.upload_file_outlined, size: 17),
                    label: Text(
                      receiptName == null ? 'Choose file' : 'Replace',
                    ),
                  ),
                  if (cameraAvailable)
                    OutlinedButton.icon(
                      onPressed: _saving
                          ? null
                          : () => _pickReceipt(ReceiptSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined, size: 17),
                      label: const Text('Take photo'),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'PDF or image, up to 10 MB.',
                style: TextStyle(fontSize: 11, color: _muted),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: _danger)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving || budgets.isEmpty ? null : _save,
          child: _saving
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(expense == null ? 'Add expense' : 'Save'),
        ),
      ],
    );
  }
}

/// What's left in the budget for the expense's year, and whether this
/// expense takes it over budget.
class _BudgetHint extends ConsumerWidget {
  const _BudgetHint({
    required this.budget,
    required this.date,
    required this.amountCents,
    this.editing,
  });

  final Budget budget;
  final DateTime date;
  final int amountCents;
  final Expense? editing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expenses = ref.watch(expensesProvider(date.year)).valueOrNull;
    if (expenses == null) return const SizedBox.shrink();
    final balance = BudgetBalance.compute(
      budget: budget,
      year: date.year,
      expenses: expenses.where((e) => e.id != editing?.id),
    );
    if (!balance.hasLimit) {
      return Text(
        '${formatEuros(balance.spentCents)} spent on ${budget.name} in '
        '${date.year}'
        '${amountCents > 0 ? '; ${formatEuros(balance.spentCents + amountCents)} with this' : ''}.',
        style: TextStyle(fontSize: 11, color: _muted),
      );
    }
    final after = balance.remainingCents - amountCents;
    final over = after < 0;
    return Text(
      over
          ? 'This takes ${budget.name} ${formatEuros(-after)} over its '
                '${date.year} budget.'
          : '${formatEuros(balance.remainingCents)} left in ${budget.name} '
                'for ${date.year}'
                '${amountCents > 0 ? '; ${formatEuros(after)} after this' : ''}.',
      style: TextStyle(fontSize: 11, color: over ? _danger : _muted),
    );
  }
}
