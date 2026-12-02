import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/application/settings_providers.dart';
import '../application/budget_providers.dart';
import '../domain/expense.dart';
import '../domain/expense_email_template.dart';
import '../domain/money.dart';
import '../../../core/theme/tempo_palette.dart';

Color get _muted => themed(const Color(0xFF858A9A));
Color get _danger => themed(const Color(0xFFCE5252));

/// Asks before emailing [expense] with its receipt, then sends it from the
/// user's Gmail. Without an address in Settings → Budgets it says so
/// instead. Returns whether it was sent.
Future<bool> showSendExpenseDialog(
  BuildContext context, {
  required Expense expense,
  required String budgetName,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final sent = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => SendExpenseDialog(expense: expense, budgetName: budgetName),
  );
  if (sent != null) {
    messenger.showSnackBar(SnackBar(content: Text('Emailed to $sent.')));
  }
  return sent != null;
}

class SendExpenseDialog extends ConsumerStatefulWidget {
  const SendExpenseDialog({
    super.key,
    required this.expense,
    required this.budgetName,
  });

  final Expense expense;
  final String budgetName;

  @override
  ConsumerState<SendExpenseDialog> createState() => _SendExpenseDialogState();
}

class _SendExpenseDialogState extends ConsumerState<SendExpenseDialog> {
  bool _sending = false;
  String? _error;

  // Runs straight from the click: on web, Google's permission popup is only
  // allowed then.
  Future<void> _send(String to) async {
    final settings = ref.read(settingsProvider);
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref
          .read(expenseMailerProvider)
          .send(
            widget.expense,
            to: to,
            budgetName: widget.budgetName,
            template: ExpenseEmailTemplate(
              subject:
                  settings.expenseEmailSubject ??
                  ExpenseEmailTemplate.defaultSubject,
              body:
                  settings.expenseEmailBody ?? ExpenseEmailTemplate.defaultBody,
            ),
          );
      if (mounted) Navigator.of(context).pop(to);
    } catch (error) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = '$error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final to = ref.watch(settingsProvider).expenseEmail;
    final expense = widget.expense;
    final what =
        '“${expense.description}” '
        '(${formatEuros(expense.amountCents, forceDecimals: true)}, '
        '${widget.budgetName})';

    if (to == null) {
      return AlertDialog(
        title: const Text('Email this expense?'),
        content: const Text(
          'Add the address to send expenses to in Settings → Budgets first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      );
    }

    return AlertDialog(
      title: Text(
        expense.wasEmailed
            ? 'Email this expense again?'
            : 'Email this expense?',
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Send $what with its receipt to $to from your Gmail?'),
            const SizedBox(height: 10),
            Text(
              'Google asks for permission to send mail as you the first '
              'time (and again after about an hour).',
              style: TextStyle(fontSize: 12, color: _muted),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: _danger)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: const Text('Later'),
        ),
        FilledButton.icon(
          onPressed: _sending ? null : () => _send(to),
          icon: _sending
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.send_outlined, size: 17),
          label: Text(_sending ? 'Sending…' : 'Send'),
        ),
      ],
    );
  }
}
