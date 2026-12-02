import 'package:intl/intl.dart';

import 'expense.dart';
import 'money.dart';

/// A placeholder that can be used in the expense email template.
class ExpensePlaceholder {
  const ExpensePlaceholder(this.name, this.description);

  final String name;
  final String description;

  /// As typed in a template, e.g. `{{amount}}`.
  String get token => '{{$name}}';
}

/// The subject and body of the email sent for an expense, with
/// `{{placeholder}}`s filled in per expense. Set in Settings → Budgets.
class ExpenseEmailTemplate {
  const ExpenseEmailTemplate({required this.subject, required this.body});

  static const placeholders = [
    ExpensePlaceholder('description', 'What was bought'),
    ExpensePlaceholder('amount', 'Amount, e.g. €249.50'),
    ExpensePlaceholder('date', 'Date, e.g. 2 March 2026'),
    ExpensePlaceholder('budget', 'Budget name'),
    ExpensePlaceholder('receipt', 'Receipt file name'),
  ];

  static const defaultSubject =
      'Expense: {{description}} – {{amount}} ({{budget}})';

  static const defaultBody =
      'Hi,\n'
      '\n'
      'Please find attached the receipt for this expense:\n'
      '\n'
      'Budget: {{budget}}\n'
      'Description: {{description}}\n'
      'Date: {{date}}\n'
      'Amount: {{amount}}\n'
      '\n'
      'Kind regards';

  static const defaults = ExpenseEmailTemplate(
    subject: defaultSubject,
    body: defaultBody,
  );

  final String subject;
  final String body;

  bool get isDefault => subject == defaultSubject && body == defaultBody;

  static final _token = RegExp(r'\{\{\s*([A-Za-z_]+)\s*\}\}');

  /// The placeholders' values for [expense].
  static Map<String, String> valuesFor(Expense expense, String budgetName) => {
    'description': expense.description,
    'amount': formatEuros(expense.amountCents, forceDecimals: true),
    'date': DateFormat('d MMMM y').format(expense.date),
    'budget': budgetName,
    'receipt': expense.receipt?.fileName ?? '',
  };

  /// Fills in [text]'s placeholders (case-insensitive, spaces allowed:
  /// `{{ Amount }}`). Unknown ones are left as typed.
  static String fill(String text, Map<String, String> values) =>
      text.replaceAllMapped(_token, (match) {
        final value = values[match.group(1)!.toLowerCase()];
        return value ?? match.group(0)!;
      });

  /// Placeholders in [text] that don't exist, as typed (e.g. `{{ammount}}`).
  static List<String> unknownIn(String text) {
    final known = {for (final p in placeholders) p.name};
    return <String>{
      for (final match in _token.allMatches(text))
        if (!known.contains(match.group(1)!.toLowerCase())) match.group(0)!,
    }.toList();
  }

  /// The subject for [expense], on one line (headers can't break).
  String subjectFor(Expense expense, String budgetName) => fill(
    subject,
    valuesFor(expense, budgetName),
  ).replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ').trim();

  String bodyFor(Expense expense, String budgetName) =>
      fill(body, valuesFor(expense, budgetName));
}
