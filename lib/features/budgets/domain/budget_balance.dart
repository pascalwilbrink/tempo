import 'budget.dart';
import 'expense.dart';

/// A budget's balance for one year, in euro cents.
class BudgetBalance {
  const BudgetBalance._({
    required this.budget,
    required this.year,
    required this.amountCents,
    required this.spentCents,
    required this.expenses,
  });

  /// [expenses] may include other budgets and years; only this budget's
  /// expenses dated in [year] count.
  factory BudgetBalance.compute({
    required Budget budget,
    required int year,
    required Iterable<Expense> expenses,
  }) {
    final mine =
        expenses
            .where((e) => e.budgetId == budget.id && e.date.year == year)
            .toList()
          ..sort((a, b) {
            final byDate = b.date.compareTo(a.date);
            return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
          });
    return BudgetBalance._(
      budget: budget,
      year: year,
      amountCents: budget.hasLimit ? budget.amountFor(year) ?? 0 : 0,
      spentCents: mine.fold(0, (sum, e) => sum + e.amountCents),
      expenses: mine,
    );
  }

  final Budget budget;
  final int year;
  final int amountCents;
  final int spentCents;

  /// This year's expenses, newest first.
  final List<Expense> expenses;

  /// Whether there is an amount to stay within; without one, only
  /// [spentCents] means anything.
  bool get hasLimit => budget.hasLimit;

  int get remainingCents => amountCents - spentCents;

  bool get isOverBudget => hasLimit && spentCents > amountCents;

  /// Spent share of the amount, clamped to 0..1 (0 without a limit).
  double get spentFraction => !hasLimit
      ? 0
      : amountCents <= 0
      ? (spentCents > 0 ? 1 : 0)
      : (spentCents / amountCents).clamp(0, 1).toDouble();

  int get missingReceipts => expenses.where((e) => e.receipt == null).length;

  /// Expenses with a receipt that haven't been emailed yet.
  int get notSent => expenses.where((e) => e.readyToSend).length;
}
