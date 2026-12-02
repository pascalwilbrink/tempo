import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/budgets/domain/expense.dart';
import 'package:tempo/features/budgets/domain/expense_mail.dart';

Expense _expense({String fileName = 'ticket.pdf', String? description}) =>
    Expense(
      id: 'e1',
      budgetId: 'rnd',
      date: DateTime(2026, 3, 2),
      amountCents: 24950,
      description: description ?? 'Flutter conference ticket',
      receipt: ExpenseReceipt(
        fileName: fileName,
        storagePath: 'x',
        contentType: 'application/pdf',
        size: 4,
      ),
      createdAt: DateTime(2026, 3, 2),
      updatedAt: DateTime(2026, 3, 2),
    );

final _pdf = Uint8List.fromList(utf8.encode('%PDF'));

void main() {
  test('composes the subject and body from the expense', () {
    final mail = ExpenseMail.forExpense(
      to: 'finance@example.com',
      expense: _expense(),
      budgetName: 'R&D',
      receiptBytes: _pdf,
    );

    expect(mail.subject, 'Expense: Flutter conference ticket – €249.50 (R&D)');
    expect(mail.body, contains('Budget: R&D'));
    expect(mail.body, contains('Date: 2 March 2026'));
    expect(mail.body, contains('Amount: €249.50'));
    expect(mail.attachmentName, 'ticket.pdf');
  });

  test('builds a MIME message with the receipt attached', () {
    final mime = ExpenseMail.forExpense(
      to: 'finance@example.com',
      expense: _expense(),
      budgetName: 'R&D',
      receiptBytes: _pdf,
    ).toMime(boundary: 'b');

    expect(mime, startsWith('To: finance@example.com\r\n'));
    // The subject has "€" and "–", so it is encoded.
    expect(mime, contains('Subject: =?UTF-8?B?'));
    expect(mime, contains('Content-Type: multipart/mixed; boundary="b"'));
    expect(
      mime,
      contains('Content-Disposition: attachment; filename="ticket.pdf"'),
    );
    expect(mime, contains(base64.encode(_pdf)));
    expect(mime, endsWith('--b--\r\n'));

    final subject = RegExp(r'=\?UTF-8\?B\?(.+)\?=').firstMatch(mime)!.group(1)!;
    expect(
      utf8.decode(base64.decode(subject)),
      'Expense: Flutter conference ticket – €249.50 (R&D)',
    );
  });

  test('encodes non-ASCII file names', () {
    final mime = ExpenseMail.forExpense(
      to: 'a@b.nl',
      expense: _expense(fileName: 'bon café.pdf'),
      budgetName: 'R&D',
      receiptBytes: _pdf,
    ).toMime();

    expect(mime, contains('filename="bon caf_.pdf"'));
    expect(mime, contains("filename*=UTF-8''bon%20caf%C3%A9.pdf"));
  });

  test('gives Gmail an unpadded base64url message', () {
    final raw = ExpenseMail.forExpense(
      to: 'a@b.nl',
      expense: _expense(),
      budgetName: 'R&D',
      receiptBytes: _pdf,
    ).toGmailRaw();

    expect(raw, isNot(contains('=')));
    expect(raw, isNot(contains('+')));
    expect(raw, isNot(contains('/')));
    final decoded = utf8.decode(base64Url.decode(base64Url.normalize(raw)));
    expect(decoded, startsWith('To: a@b.nl'));
  });

  test('refuses expenses without a receipt', () {
    final expense = Expense(
      id: 'e',
      budgetId: 'b',
      date: DateTime(2026),
      amountCents: 1,
      description: 'x',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    expect(
      () => ExpenseMail.forExpense(
        to: 'a@b.nl',
        expense: expense,
        budgetName: 'b',
        receiptBytes: _pdf,
      ),
      throwsArgumentError,
    );
  });
}
