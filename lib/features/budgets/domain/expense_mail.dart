import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';

import 'expense.dart';
import 'money.dart';

/// The email sent for an expense: one text part and the receipt.
class ExpenseMail {
  const ExpenseMail({
    required this.to,
    required this.subject,
    required this.body,
    required this.attachmentName,
    required this.attachmentType,
    required this.attachment,
  });

  /// Composes the email for [expense] with its receipt's [receiptBytes].
  factory ExpenseMail.forExpense({
    required String to,
    required Expense expense,
    required String budgetName,
    required Uint8List receiptBytes,
  }) {
    final receipt = expense.receipt;
    if (receipt == null) {
      throw ArgumentError('An expense is only emailed with its receipt.');
    }
    final amount = formatEuros(expense.amountCents, forceDecimals: true);
    return ExpenseMail(
      to: to,
      subject: 'Expense: ${expense.description} – $amount ($budgetName)',
      body: [
        'Hi,',
        '',
        'Please find attached the receipt for this expense:',
        '',
        'Budget: $budgetName',
        'Description: ${expense.description}',
        'Date: ${DateFormat('d MMMM y').format(expense.date)}',
        'Amount: $amount',
        '',
        'Kind regards',
      ].join('\r\n'),
      attachmentName: receipt.fileName,
      attachmentType: receipt.contentType,
      attachment: receiptBytes,
    );
  }

  final String to;
  final String subject;
  final String body;
  final String attachmentName;
  final String attachmentType;
  final Uint8List attachment;

  /// The message as RFC 2822 / MIME text: `multipart/mixed` with a UTF-8
  /// text part and the attachment, both base64. Non-ASCII subjects and file
  /// names are encoded (RFC 2047 / RFC 2231).
  String toMime({String boundary = 'tempo-expense-boundary'}) {
    final name = _asciiName(attachmentName);
    final lines = [
      'To: $to',
      'Subject: ${_encodeHeader(subject)}',
      'MIME-Version: 1.0',
      'Content-Type: multipart/mixed; boundary="$boundary"',
      '',
      '--$boundary',
      'Content-Type: text/plain; charset="UTF-8"',
      'Content-Transfer-Encoding: base64',
      '',
      _wrap(base64.encode(utf8.encode(body))),
      '--$boundary',
      'Content-Type: $attachmentType; name="$name"',
      'Content-Transfer-Encoding: base64',
      'Content-Disposition: attachment; filename="$name"'
          '${name == attachmentName ? '' : "; filename*=UTF-8''${Uri.encodeComponent(attachmentName)}"}',
      '',
      _wrap(base64.encode(attachment)),
      '--$boundary--',
      '',
    ];
    return lines.join('\r\n');
  }

  /// What the Gmail API's `messages.send` takes as `raw`.
  String toGmailRaw() =>
      base64Url.encode(utf8.encode(toMime())).replaceAll('=', '');

  static bool _isAscii(String value) =>
      value.codeUnits.every((unit) => unit >= 0x20 && unit < 0x7f);

  static String _encodeHeader(String value) => _isAscii(value)
      ? value
      : '=?UTF-8?B?${base64.encode(utf8.encode(value))}?=';

  /// The file name with anything but plain ASCII (and quotes) replaced.
  static String _asciiName(String value) =>
      value.replaceAll(RegExp(r'[^\x20-\x7e]|"'), '_');

  static String _wrap(String base64Text) {
    final lines = <String>[];
    for (var i = 0; i < base64Text.length; i += 76) {
      lines.add(
        base64Text.substring(
          i,
          i + 76 > base64Text.length ? base64Text.length : i + 76,
        ),
      );
    }
    return lines.join('\r\n');
  }
}
