import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/budget_providers.dart';
import '../domain/budget.dart';
import '../domain/money.dart';
import '../../../core/theme/tempo_palette.dart';

/// Creates a budget, or edits [budget]: its name, description and the
/// amount for a year (other years keep theirs).
Future<void> showBudgetDialog(
  BuildContext context, {
  Budget? budget,
  int? year,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      BudgetDialog(budget: budget, year: year ?? DateTime.now().year),
);

class BudgetDialog extends ConsumerStatefulWidget {
  const BudgetDialog({super.key, this.budget, required this.year});

  final Budget? budget;
  final int year;

  @override
  ConsumerState<BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends ConsumerState<BudgetDialog> {
  late final _name = TextEditingController(text: widget.budget?.name);
  late final _description = TextEditingController(
    text: widget.budget?.description,
  );
  late int _year = widget.year;

  /// Off for budgets that only group expenses (e.g. phone costs).
  late bool _hasLimit = widget.budget?.hasLimit ?? true;
  late final _amount = TextEditingController(text: _amountText(_year));
  bool _saving = false;
  String? _error;

  String _amountText(int year) {
    final cents = widget.budget?.amountFor(year);
    if (cents == null) return '';
    return cents % 100 == 0
        ? '${cents ~/ 100}'
        : (cents / 100).toStringAsFixed(2);
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cents = parseEuros(_amount.text);
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Enter a name.');
      return;
    }
    if (_hasLimit && cents == null) {
      setState(() => _error = 'Enter the amount in euros, e.g. 5000.');
      return;
    }
    final amount = _hasLimit ? cents : null;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repository = ref.read(budgetRepositoryProvider);
      final budget = widget.budget;
      if (budget == null) {
        await repository.createBudget(
          name: _name.text,
          description: _description.text,
          year: _year,
          amountCents: amount,
        );
      } else {
        await repository.updateBudget(
          budget,
          name: _name.text,
          description: _description.text,
          year: _year,
          amountCents: amount,
        );
      }
      if (mounted) Navigator.of(context).pop();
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
    final budget = widget.budget;
    final thisYear = DateTime.now().year;
    final inherited =
        budget != null &&
        !budget.hasAmountFor(_year) &&
        budget.amountFor(_year) != null;
    return AlertDialog(
      title: Text(budget == null ? 'New budget' : 'Edit budget'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              autofocus: budget == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. R&D',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _description,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                hintText: 'e.g. Courses, conferences and books',
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              value: _hasLimit,
              contentPadding: EdgeInsets.zero,
              title: const Text('Yearly limit', style: TextStyle(fontSize: 13)),
              subtitle: Text(
                _hasLimit
                    ? 'Spend up to an amount each year'
                    : 'No limit: only totals what you spend, e.g. phone costs',
                style: const TextStyle(fontSize: 11),
              ),
              onChanged: _saving
                  ? null
                  : (value) => setState(() {
                      _hasLimit = value;
                      _error = null;
                    }),
            ),
            if (_hasLimit)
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
                      decoration: InputDecoration(
                        labelText: 'Amount',
                        prefixText: '€ ',
                        helperText: inherited
                            ? 'Same as ${_lastYearWithAmount(budget, _year)} '
                                  'until you save'
                            : 'Resets every year; no carry-over',
                      ),
                      onSubmitted: (_) => _save(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 110,
                    child: DropdownButtonFormField<int>(
                      initialValue: _year,
                      decoration: const InputDecoration(labelText: 'For year'),
                      items: [
                        for (
                          var year = thisYear - 1;
                          year <= thisYear + 1;
                          year++
                        )
                          DropdownMenuItem(value: year, child: Text('$year')),
                      ],
                      onChanged: _saving
                          ? null
                          : (year) => setState(() {
                              _year = year!;
                              _amount.text = _amountText(year);
                            }),
                    ),
                  ),
                ],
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
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(budget == null ? 'Add budget' : 'Save'),
        ),
      ],
    );
  }

  static int _lastYearWithAmount(Budget budget, int year) {
    final years = budget.amounts.keys.toList()..sort();
    final earlier = years.where((y) => y < year);
    return earlier.isEmpty ? years.first : earlier.last;
  }
}
