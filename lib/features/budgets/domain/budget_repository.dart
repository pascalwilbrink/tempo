import 'dart:typed_data';

import 'budget.dart';
import 'expense.dart';

abstract interface class BudgetRepository {
  /// All budgets, archived ones included, by name.
  Stream<List<Budget>> watchBudgets();

  /// Creates a budget with [amountCents] for [year]; returns its id.
  Future<String> createBudget({
    required String name,
    String? description,
    required int year,
    required int amountCents,
  });

  /// Renames a budget and sets its amount for [year] (other years keep
  /// theirs).
  Future<void> updateBudget(
    Budget budget, {
    required String name,
    String? description,
    required int year,
    required int amountCents,
  });

  Future<void> setArchived(Budget budget, {required bool archived});

  /// Expenses dated in [year], newest first.
  Stream<List<Expense>> watchExpenses(int year);

  /// Creates an expense; returns its id.
  Future<String> createExpense(ExpenseDraft draft);

  Future<void> updateExpense(Expense expense, ExpenseDraft draft);

  /// Deletes an expense and its receipt.
  Future<void> deleteExpense(Expense expense);

  /// Uploads [bytes] as the expense's receipt, replacing an earlier one.
  Future<void> attachReceipt(
    Expense expense, {
    required String fileName,
    required Uint8List bytes,
  });

  Future<void> removeReceipt(Expense expense);

  Future<Uint8List> downloadReceipt(ExpenseReceipt receipt);
}
