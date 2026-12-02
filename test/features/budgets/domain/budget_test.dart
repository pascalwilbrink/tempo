import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/budgets/domain/budget.dart';
import 'package:tempo/features/budgets/domain/budget_balance.dart';
import 'package:tempo/features/budgets/domain/expense.dart';
import 'package:tempo/features/budgets/domain/money.dart';

final _t = DateTime(2026);

Budget _budget({Map<int, int> amounts = const {2026: 500000}}) => Budget(
  id: 'rnd',
  name: 'R&D',
  amounts: amounts,
  createdAt: _t,
  updatedAt: _t,
);

Expense _expense(
  String id,
  DateTime date,
  int cents, {
  String budget = 'rnd',
  bool receipt = true,
}) => Expense(
  id: id,
  budgetId: budget,
  date: date,
  amountCents: cents,
  description: id,
  receipt: receipt
      ? const ExpenseReceipt(
          fileName: 'r.pdf',
          storagePath: 'x',
          contentType: 'application/pdf',
          size: 1,
        )
      : null,
  createdAt: date,
  updatedAt: date,
);

void main() {
  group('money', () {
    test('formats cents as euros', () {
      expect(formatEuros(500000), '€5,000');
      expect(formatEuros(24950), '€249.50');
      expect(formatEuros(-12000), '-€120');
    });

    test('parses amounts typed in either notation', () {
      expect(parseEuros('5000'), 500000);
      expect(parseEuros('249.5'), 24950);
      expect(parseEuros('249,50'), 24950);
      expect(parseEuros('€ 1.234,56'), 123456);
      expect(parseEuros('1,234.56'), 123456);
      expect(parseEuros('1.234'), 123400);
      expect(parseEuros(''), isNull);
      expect(parseEuros('12.345'), 1234500);
      expect(parseEuros('abc'), isNull);
    });
  });

  group('amount per year', () {
    final budget = _budget(amounts: {2025: 450000, 2027: 550000});

    test('uses the year itself, else the latest earlier year', () {
      expect(budget.amountFor(2025), 450000);
      expect(budget.amountFor(2026), 450000);
      expect(budget.amountFor(2027), 550000);
      expect(budget.amountFor(2030), 550000);
      expect(budget.hasAmountFor(2026), isFalse);
    });

    test('falls back to the earliest year before the first amount', () {
      expect(budget.amountFor(2024), 450000);
      expect(_budget(amounts: const {}).amountFor(2026), isNull);
    });
  });

  group('BudgetBalance', () {
    test('sums this budget\'s expenses in the year', () {
      final balance = BudgetBalance.compute(
        budget: _budget(),
        year: 2026,
        expenses: [
          _expense('ticket', DateTime(2026, 3, 1), 24900),
          _expense('book', DateTime(2026, 5, 2), 4550, receipt: false),
          _expense('last year', DateTime(2025, 12, 30), 100000),
          _expense('chair', DateTime(2026, 4, 1), 30000, budget: 'wfh'),
        ],
      );

      expect(balance.amountCents, 500000);
      expect(balance.spentCents, 29450);
      expect(balance.remainingCents, 470550);
      expect(balance.isOverBudget, isFalse);
      expect(balance.spentFraction, closeTo(0.0589, 1e-4));
      expect(balance.expenses.map((e) => e.id), ['book', 'ticket']);
      expect(balance.missingReceipts, 1);
    });

    test('goes over budget without capping what was spent', () {
      final balance = BudgetBalance.compute(
        budget: _budget(amounts: const {2026: 50000}),
        year: 2026,
        expenses: [
          _expense('desk', DateTime(2026, 2, 1), 45000),
          _expense('lamp', DateTime(2026, 2, 3), 17000),
        ],
      );

      expect(balance.isOverBudget, isTrue);
      expect(balance.remainingCents, -12000);
      expect(balance.spentFraction, 1);
    });
  });

  test('accepts PDFs and images as receipts', () {
    expect(receiptContentType('Invoice.PDF'), 'application/pdf');
    expect(receiptContentType('photo.heic'), 'image/heic');
    expect(receiptContentType('notes.txt'), isNull);
    expect(receiptContentType('no-extension'), isNull);
  });

  test('a budget without a limit only totals what was spent', () {
    final phone = Budget(
      id: 'phone',
      name: 'Mobile phone',
      amounts: const {2026: 100},
      hasLimit: false,
      createdAt: _t,
      updatedAt: _t,
    );
    final balance = BudgetBalance.compute(
      budget: phone,
      year: 2026,
      expenses: [
        _expense('January', DateTime(2026, 1, 31), 2500, budget: 'phone'),
        _expense('February', DateTime(2026, 2, 28), 2500, budget: 'phone'),
      ],
    );

    expect(balance.hasLimit, isFalse);
    expect(balance.spentCents, 5000);
    expect(balance.amountCents, 0);
    expect(balance.isOverBudget, isFalse);
    expect(balance.spentFraction, 0);
  });
}
