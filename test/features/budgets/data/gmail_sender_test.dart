import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tempo/features/budgets/application/expense_mailer.dart';
import 'package:tempo/features/budgets/data/gmail_sender.dart';
import 'package:tempo/features/budgets/domain/expense.dart';

import '../../../helpers/fake_budget_repository.dart';

class _NoAuth implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

FirebaseGmailSender _sender(MockClient client) => FirebaseGmailSender(
  auth: _NoAuth(),
  client: client,
  accessToken: 'token-1',
);

void main() {
  group('FirebaseGmailSender', () {
    test('posts the raw message with the access token', () async {
      late http.Request sent;
      final sender = _sender(
        MockClient((request) async {
          sent = request;
          return http.Response(jsonEncode({'id': 'msg-1'}), 200);
        }),
      );

      expect(await sender.send('cmF3'), 'msg-1');
      expect(
        sent.url.toString(),
        'https://gmail.googleapis.com/gmail/v1/users/me/messages/send',
      );
      expect(sent.headers['Authorization'], 'Bearer token-1');
      expect(jsonDecode(sent.body), {'raw': 'cmF3'});
    });

    test('forgets an expired token so the next send asks again', () async {
      final sender = _sender(MockClient((_) async => http.Response('{}', 401)));

      await expectLater(
        sender.send('x'),
        throwsA(
          isA<GmailException>().having(
            (e) => e.message,
            'message',
            contains('expired'),
          ),
        ),
      );
      expect(sender.hasToken, isFalse);
    });

    test('says when the Gmail API is not enabled', () async {
      final sender = _sender(
        MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': {
                'message':
                    'Gmail API has not been used in project 123 before or '
                    'it is disabled.',
              },
            }),
            403,
          ),
        ),
      );

      await expectLater(
        sender.send('x'),
        throwsA(
          isA<GmailException>().having(
            (e) => e.message,
            'message',
            contains('not enabled'),
          ),
        ),
      );
    });
  });

  test('the mailer asks for permission before anything else, then records '
      'the send', () async {
    final steps = <String>[];
    final repository = _RecordingRepository(steps);
    final gmail = _RecordingGmail(steps);
    final mailer = ExpenseMailer(repository: repository, gmail: gmail);
    final expense = Expense(
      id: 'e1',
      budgetId: 'rnd',
      date: DateTime(2026, 3, 2),
      amountCents: 24950,
      description: 'Ticket',
      receipt: const ExpenseReceipt(
        fileName: 'ticket.pdf',
        storagePath: 'x',
        contentType: 'application/pdf',
        size: 3,
      ),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    await mailer.send(expense, to: 'finance@example.com', budgetName: 'R&D');

    expect(steps, ['authorize', 'download', 'send']);
    expect(repository.emailed, [('e1', 'finance@example.com')]);
    final mime = utf8.decode(base64Url.decode(base64Url.normalize(gmail.raw!)));
    expect(mime, startsWith('To: finance@example.com'));
  });
}

class _RecordingRepository extends FakeBudgetRepository {
  _RecordingRepository(this.steps);

  final List<String> steps;

  @override
  Future<Uint8List> downloadReceipt(ExpenseReceipt receipt) async {
    steps.add('download');
    return super.downloadReceipt(receipt);
  }
}

class _RecordingGmail implements GmailSender {
  _RecordingGmail(this.steps);

  final List<String> steps;
  String? raw;

  @override
  Future<void> authorize() async => steps.add('authorize');

  @override
  Future<String> send(String raw) async {
    steps.add('send');
    this.raw = raw;
    return 'msg-1';
  }
}
