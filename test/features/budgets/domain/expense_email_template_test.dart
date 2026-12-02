import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/budgets/domain/expense.dart';
import 'package:tempo/features/budgets/domain/expense_email_template.dart';
import 'package:tempo/features/budgets/domain/expense_mail.dart';

final _expense = Expense(
  id: 'e1',
  budgetId: 'rnd',
  date: DateTime(2026, 3, 2),
  amountCents: 24950,
  description: 'Flutter conference ticket',
  receipt: const ExpenseReceipt(
    fileName: 'ticket.pdf',
    storagePath: 'x',
    contentType: 'application/pdf',
    size: 4,
  ),
  createdAt: DateTime(2026, 3, 2),
  updatedAt: DateTime(2026, 3, 2),
);

void main() {
  test('fills every placeholder, ignoring case and spaces', () {
    const template = ExpenseEmailTemplate(
      subject: 'Declaratie {{ Budget }}: {{amount}}',
      body: '{{description}} on {{date}} ({{AMOUNT}}), see {{receipt}}.',
    );

    expect(template.subjectFor(_expense, 'R&D'), 'Declaratie R&D: €249.50');
    expect(
      template.bodyFor(_expense, 'R&D'),
      'Flutter conference ticket on 2 March 2026 (€249.50), see ticket.pdf.',
    );
  });

  test('leaves unknown placeholders as typed and lists them', () {
    const text = 'Total {{ammount}} for {{budget}} {{ammount}} {{who}}';
    expect(
      ExpenseEmailTemplate.fill(text, const {'budget': 'R&D'}),
      'Total {{ammount}} for R&D {{ammount}} {{who}}',
    );
    expect(ExpenseEmailTemplate.unknownIn(text), ['{{ammount}}', '{{who}}']);
    expect(
      ExpenseEmailTemplate.unknownIn(ExpenseEmailTemplate.defaultBody),
      isEmpty,
    );
  });

  test('keeps the subject on one line', () {
    const template = ExpenseEmailTemplate(
      subject: 'Expense\n{{amount}}',
      body: '',
    );
    expect(template.subjectFor(_expense, 'R&D'), 'Expense €249.50');
  });

  test('the default template gives the original email', () {
    expect(
      ExpenseEmailTemplate.defaults.subjectFor(_expense, 'R&D'),
      'Expense: Flutter conference ticket – €249.50 (R&D)',
    );
    expect(ExpenseEmailTemplate.defaults.isDefault, isTrue);
  });

  test('the email uses the template, with CRLF line endings', () {
    final mail = ExpenseMail.forExpense(
      to: 'a@b.nl',
      expense: _expense,
      budgetName: 'R&D',
      receiptBytes: Uint8List.fromList(utf8.encode('%PDF')),
      template: const ExpenseEmailTemplate(
        subject: 'Bon {{description}}',
        body: 'Hoi,\n\nBedrag: {{amount}}',
      ),
    );

    expect(mail.subject, 'Bon Flutter conference ticket');
    expect(mail.body, 'Hoi,\r\n\r\nBedrag: €249.50');
  });
}
