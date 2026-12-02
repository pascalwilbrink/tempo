import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/budgets/application/budget_providers.dart';
import 'package:tempo/features/budgets/domain/budget.dart';
import 'package:tempo/features/budgets/domain/expense.dart';
import 'package:tempo/features/budgets/presentation/budget_settings.dart';
import 'package:tempo/features/budgets/presentation/budgets_page.dart';
import 'package:tempo/features/reports/presentation/reports_page.dart';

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

final _expenses = [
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
}) async {
  tester.view.physicalSize = const Size(1280, 1800);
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

void main() {
  testWidgets('shows what is left per budget, and over budget in red', (
    tester,
  ) async {
    await _pump(tester, const BudgetsPage());

    // R&D: €5,000 − €295.
    expect(find.text('€4,705'), findsOneWidget);
    expect(find.text('left'), findsOneWidget);
    expect(find.text('€295 spent of €5,000'), findsOneWidget);
    expect(find.text('1 receipt missing'), findsOneWidget);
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
}
