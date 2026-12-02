import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/budgets/application/budget_providers.dart';
import 'package:tempo/features/budgets/data/gmail_sender.dart';
import 'package:tempo/features/budgets/domain/budget.dart';
import 'package:tempo/features/budgets/domain/expense.dart';
import 'package:tempo/features/budgets/presentation/budget_settings.dart';
import 'package:tempo/features/budgets/presentation/budgets_page.dart';
import 'package:tempo/features/reports/presentation/reports_page.dart';
import 'package:tempo/features/settings/application/settings_providers.dart';
import 'package:tempo/features/settings/domain/settings_repository.dart';
import 'package:tempo/features/settings/domain/user_settings.dart';

import '../../../helpers/fake_budget_repository.dart';

final _year = DateTime.now().year;
final _t = DateTime(_year);

final _budgets = [
  Budget(
    id: 'rnd',
    name: 'R&D',
    description: 'Courses and conferences',
    amounts: {_year: 500000},
    createdAt: _t,
    updatedAt: _t,
  ),
  Budget(
    id: 'wfh',
    name: 'Work from home',
    amounts: {_year - 1: 50000},
    createdAt: _t,
    updatedAt: _t,
  ),
  Budget(
    id: 'phone',
    name: 'Mobile phone',
    amounts: const {},
    hasLimit: false,
    createdAt: _t,
    updatedAt: _t,
  ),
];

Expense _expense(
  String id,
  String budget,
  int cents, {
  bool receipt = true,
  int month = 3,
}) => Expense(
  id: id,
  budgetId: budget,
  date: DateTime(_year, month, 2),
  amountCents: cents,
  description: id,
  receipt: receipt
      ? ExpenseReceipt(
          fileName: '$id.pdf',
          storagePath: 'users/u/receipts/$id/$id.pdf',
          contentType: 'application/pdf',
          size: 3,
        )
      : null,
  createdAt: _t,
  updatedAt: _t,
);

class _FakeGmail implements GmailSender {
  final sent = <String>[];
  var authorized = 0;

  @override
  Future<void> authorize() async => authorized++;

  @override
  Future<String> send(String raw) async {
    sent.add(raw);
    return 'msg-${sent.length}';
  }
}

class _FakeSettings implements SettingsRepository {
  final saved = <UserSettings>[];

  @override
  Stream<UserSettings> watchSettings() => const Stream.empty();

  @override
  Future<void> saveSettings(UserSettings settings) async => saved.add(settings);
}

final _expenses = [
  Expense(
    id: 'Hotel',
    budgetId: 'rnd',
    date: DateTime(_year, 6, 1),
    amountCents: 10000,
    description: 'Hotel',
    receipt: const ExpenseReceipt(
      fileName: 'hotel.pdf',
      storagePath: 'x',
      contentType: 'application/pdf',
      size: 3,
    ),
    createdAt: _t,
    updatedAt: _t,
    emailedAt: DateTime(_year, 6, 3),
    emailedTo: 'finance@example.com',
  ),
  Expense(
    id: 'Phone bill',
    budgetId: 'phone',
    date: DateTime(_year, 1, 31),
    amountCents: 2599,
    description: 'Phone bill',
    receipt: const ExpenseReceipt(
      fileName: 'bill.pdf',
      storagePath: 'x',
      contentType: 'application/pdf',
      size: 3,
    ),
    createdAt: _t,
    updatedAt: _t,
    emailedAt: DateTime(_year, 2, 1),
    emailedTo: 'finance@example.com',
  ),
  _expense('Conference ticket', 'rnd', 24950),
  _expense('Flutter book', 'rnd', 4550, receipt: false, month: 4),
  _expense('Desk', 'wfh', 45000),
  _expense('Lamp', 'wfh', 17000, month: 5),
];

Future<FakeBudgetRepository> _pump(
  WidgetTester tester,
  Widget child, {
  List<Budget>? budgets,
  List<String>? saved,
  PickedReceipt? picked,
  String? expenseEmail,
  String? expenseEmailSubject,
  _FakeGmail? gmail,
  _FakeSettings? settings,
  Size size = const Size(1280, 2600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repository = FakeBudgetRepository();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        budgetRepositoryProvider.overrideWithValue(repository),
        budgetsProvider.overrideWith(
          (ref) => Stream.value(budgets ?? _budgets),
        ),
        expensesProvider.overrideWith(
          (ref, year) => Stream.value(year == _year ? _expenses : const []),
        ),
        receiptCameraAvailableProvider.overrideWithValue(false),
        gmailSenderProvider.overrideWithValue(gmail ?? _FakeGmail()),
        settingsRepositoryProvider.overrideWithValue(
          settings ?? _FakeSettings(),
        ),
        settingsStreamProvider.overrideWith(
          (ref) => Stream.value(
            UserSettings(
              expenseEmail: expenseEmail,
              expenseEmailSubject: expenseEmailSubject,
            ),
          ),
        ),
        receiptPickerProvider.overrideWithValue((source) async => picked),
        reportFileSaverProvider.overrideWithValue((name, bytes) async {
          saved?.add(name);
          return true;
        }),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
  await tester.pumpAndSettle();
  return repository;
}

/// The "More" menu button on an expense's row.
Finder _moreOf(String description) => find.descendant(
  of: find
      .ancestor(of: find.text(description), matching: find.byType(InkWell))
      .first,
  matching: find.byTooltip('More'),
);

void main() {
  testWidgets('shows what is left per budget, and over budget in red', (
    tester,
  ) async {
    await _pump(tester, const BudgetsPage());

    // R&D: €5,000 − €395.
    expect(find.text('€4,605'), findsOneWidget);
    expect(find.text('left'), findsOneWidget);
    expect(find.text('€395 spent of €5,000'), findsOneWidget);
    expect(find.text('1 receipt missing'), findsOneWidget);
    // The conference ticket has a receipt but wasn't emailed.
    expect(find.text('1 not sent'), findsOneWidget);
    // Work from home: last year's €500 applies; €620 spent.
    expect(find.text('€120'), findsOneWidget);
    expect(find.text('over budget'), findsOneWidget);
    final over = tester.widget<Text>(find.text('€120'));
    expect(over.style?.color, const Color(0xFFCE5252));

    expect(find.textContaining('Receipt missing'), findsOneWidget);
    expect(find.text('Expenses in $_year'), findsOneWidget);
  });

  testWidgets('filters the list by budget and downloads receipts', (
    tester,
  ) async {
    final saved = <String>[];
    await _pump(tester, const BudgetsPage(), saved: saved);

    // The card's title (the list rows also name the budget).
    await tester.tap(find.text('Work from home').first);
    await tester.pumpAndSettle();
    expect(find.text('Work from home expenses in $_year'), findsOneWidget);
    expect(find.text('Conference ticket'), findsNothing);
    expect(find.text('Desk'), findsOneWidget);

    await tester.tap(find.byTooltip('Download Desk.pdf'));
    await tester.pumpAndSettle();
    expect(saved, ['Desk.pdf']);
  });

  testWidgets('adds an expense with a receipt and warns when over budget', (
    tester,
  ) async {
    final repository = await _pump(
      tester,
      const BudgetsPage(),
      picked: PickedReceipt(
        name: 'chair.jpg',
        bytes: Uint8List.fromList([1, 2, 3, 4]),
      ),
    );

    await tester.tap(find.byTooltip('Add Work from home expense'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Description'),
      'Chair',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Amount'), '89,95');
    await tester.pumpAndSettle();
    expect(find.textContaining('over its $_year budget'), findsOneWidget);

    await tester.tap(find.text('Choose file'));
    await tester.pumpAndSettle();
    expect(find.text('chair.jpg'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Add expense'),
      ),
    );
    await tester.pumpAndSettle();

    final draft = repository.createdExpenses.single;
    expect(draft.budgetId, 'wfh');
    expect(draft.amountCents, 8995);
    expect(draft.description, 'Chair');
    expect(repository.attachedReceipts, [('new-expense', 'chair.jpg', 4)]);
  });

  testWidgets('points to Settings when there are no budgets', (tester) async {
    await _pump(tester, const BudgetsPage(), budgets: const []);

    expect(find.text('No budgets yet'), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
  });

  testWidgets('settings adds a budget with an amount for this year', (
    tester,
  ) async {
    final repository = await _pump(tester, const BudgetSettings());

    expect(
      find.text('€5,000 in $_year · Courses and conferences'),
      findsOneWidget,
    );
    // Work from home has no amount for this year: last year's applies.
    expect(find.text('€500 in $_year'), findsOneWidget);

    await tester.tap(find.text('Add budget'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Phone');
    await tester.enterText(find.widgetWithText(TextField, 'Amount'), '300');
    await tester.tap(find.widgetWithText(FilledButton, 'Add budget').last);
    await tester.pumpAndSettle();

    expect(repository.createdBudgets, [('Phone', '', _year, 30000)]);
  });

  testWidgets('shows which expenses were emailed', (tester) async {
    await _pump(tester, const BudgetsPage());

    expect(find.textContaining('Emailed 3 Jun'), findsOneWidget);
    expect(find.textContaining('Not sent'), findsNWidgets(3));
  });

  testWidgets('asks to send after a receipt is attached, and sends on Send', (
    tester,
  ) async {
    final gmail = _FakeGmail();
    final repository = await _pump(
      tester,
      const BudgetsPage(),
      expenseEmail: 'finance@example.com',
      gmail: gmail,
      picked: PickedReceipt(
        name: 'chair.jpg',
        bytes: Uint8List.fromList([1, 2, 3, 4]),
      ),
    );

    await tester.tap(find.byTooltip('Add Work from home expense'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Description'),
      'Chair',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Amount'), '89,95');
    await tester.tap(find.text('Choose file'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Add expense'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Email this expense?'), findsOneWidget);
    expect(find.textContaining('to finance@example.com'), findsOneWidget);
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    expect(gmail.authorized, 1);
    expect(gmail.sent, hasLength(1));
    expect(repository.emailed, [('new-expense', 'finance@example.com')]);
    expect(find.text('Emailed to finance@example.com.'), findsOneWidget);
  });

  testWidgets('Later leaves the expense unsent', (tester) async {
    final gmail = _FakeGmail();
    final repository = await _pump(
      tester,
      const BudgetsPage(),
      expenseEmail: 'finance@example.com',
      gmail: gmail,
    );

    await tester.tap(_moreOf('Conference ticket'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Email this expense?'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();

    expect(gmail.sent, isEmpty);
    expect(repository.emailed, isEmpty);
  });

  testWidgets('without an address, points to Settings instead of sending', (
    tester,
  ) async {
    final gmail = _FakeGmail();
    await _pump(tester, const BudgetsPage(), gmail: gmail);

    await tester.tap(_moreOf('Conference ticket'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Settings → Budgets'), findsOneWidget);
    expect(gmail.authorized, 0);
  });

  testWidgets('settings saves the address to send expenses to', (tester) async {
    final settings = _FakeSettings();
    await _pump(tester, const BudgetSettings(), settings: settings);

    final field = find.widgetWithText(TextField, 'e.g. finance@company.com');
    await tester.enterText(field, 'not-an-email');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(settings.saved, isEmpty);

    await tester.enterText(field, ' finance@example.com ');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(settings.saved.single.expenseEmail, 'finance@example.com');
  });

  testWidgets('a budget without a limit shows what was spent', (tester) async {
    await _pump(tester, const BudgetsPage());

    // On the card and on the expense's row.
    expect(find.text('€25.99'), findsNWidgets(2));
    expect(find.text('spent'), findsOneWidget);
    expect(find.text('No limit · 1 expense in $_year'), findsOneWidget);
    // Only the two budgets with a limit have a progress bar.
    expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
  });

  testWidgets('settings adds a budget without a limit', (tester) async {
    final repository = await _pump(tester, const BudgetSettings());

    expect(find.text('No limit'), findsOneWidget);

    await tester.tap(find.text('Add budget'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Laptop');
    await tester.tap(find.text('Yearly limit'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Amount'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Add budget').last);
    await tester.pumpAndSettle();

    expect(repository.createdBudgets, [('Laptop', '', _year, null)]);
  });

  testWidgets('sends with the saved template', (tester) async {
    final gmail = _FakeGmail();
    await _pump(
      tester,
      const BudgetsPage(),
      expenseEmail: 'finance@example.com',
      expenseEmailSubject: 'Declaratie {{budget}}: {{amount}}',
      gmail: gmail,
    );

    await tester.tap(_moreOf('Conference ticket'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();

    final mime = utf8.decode(
      base64Url.decode(base64Url.normalize(gmail.sent.single)),
    );
    final subject = RegExp(
      r'Subject: =\?UTF-8\?B\?(.+)\?=',
    ).firstMatch(mime)!.group(1)!;
    expect(utf8.decode(base64.decode(subject)), 'Declaratie R&D: €249.50');
  });

  testWidgets('edits the email template with placeholders and a preview', (
    tester,
  ) async {
    final settings = _FakeSettings();
    await _pump(tester, const BudgetSettings(), settings: settings);

    // The default template, previewed for a sample expense.
    expect(
      find.text('Expense: Flutter conference ticket – €249.50 (R&D)'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Save template'), findsOneWidget);

    final subject = find.widgetWithText(TextField, 'Subject');
    await tester.enterText(subject, 'Declaratie ');
    await tester.pumpAndSettle();
    await tester.tap(find.text('{{amount}}'));
    await tester.pumpAndSettle();
    expect(find.text('Declaratie €249.50'), findsOneWidget);

    await tester.enterText(subject, 'Declaratie {{ammount}}');
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Unknown placeholder: {{ammount}}'),
      findsOneWidget,
    );

    await tester.enterText(subject, 'Declaratie {{amount}}');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save template'));
    await tester.pumpAndSettle();

    final saved = settings.saved.single;
    expect(saved.expenseEmailSubject, 'Declaratie {{amount}}');
    // The body wasn't changed, so the default stays "not set".
    expect(saved.expenseEmailBody, isNull);
  });

  testWidgets('budget settings fit on a phone', (tester) async {
    await _pump(
      tester,
      const SingleChildScrollView(child: BudgetSettings()),
      size: const Size(390, 3000),
    );
    expect(tester.takeException(), isNull);
  });
}
