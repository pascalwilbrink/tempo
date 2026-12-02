import 'dart:typed_data';

import 'package:tempo/features/budgets/domain/budget.dart';
import 'package:tempo/features/budgets/domain/budget_repository.dart';
import 'package:tempo/features/budgets/domain/expense.dart';

/// Records what the UI asks of the repository. Lists come from overridden
/// providers in the tests, not from here.
class FakeBudgetRepository implements BudgetRepository {
  final createdBudgets = <(String, String?, int, int?)>[];
  final updatedBudgets = <(String, String, int, int?)>[];
  final createdExpenses = <ExpenseDraft>[];
  final updatedExpenses = <(String, ExpenseDraft)>[];
  final deletedExpenses = <String>[];
  final attachedReceipts = <(String, String, int)>[];
  final removedReceipts = <String>[];

  @override
  Stream<List<Budget>> watchBudgets() => const Stream.empty();

  @override
  Future<String> createBudget({
    required String name,
    String? description,
    required int year,
    required int? amountCents,
  }) async {
    createdBudgets.add((name, description, year, amountCents));
    return 'new-budget';
  }

  @override
  Future<void> updateBudget(
    Budget budget, {
    required String name,
    String? description,
    required int year,
    required int? amountCents,
  }) async => updatedBudgets.add((budget.id, name, year, amountCents));

  @override
  Future<void> setArchived(Budget budget, {required bool archived}) async {}

  @override
  Stream<List<Expense>> watchExpenses(int year) => const Stream.empty();

  @override
  Future<String> createExpense(ExpenseDraft draft) async {
    createdExpenses.add(draft);
    return 'new-expense';
  }

  @override
  Future<void> updateExpense(Expense expense, ExpenseDraft draft) async =>
      updatedExpenses.add((expense.id, draft));

  @override
  Future<void> deleteExpense(Expense expense) async =>
      deletedExpenses.add(expense.id);

  final emailed = <(String, String)>[];

  @override
  Future<ExpenseReceipt> attachReceipt(
    Expense expense, {
    required String fileName,
    required Uint8List bytes,
  }) async {
    attachedReceipts.add((expense.id, fileName, bytes.length));
    return ExpenseReceipt(
      fileName: fileName,
      storagePath: 'users/u/receipts/${expense.id}/$fileName',
      contentType: receiptContentType(fileName) ?? 'application/pdf',
      size: bytes.length,
    );
  }

  @override
  Future<void> markEmailed(
    Expense expense, {
    required String to,
    required String messageId,
  }) async => emailed.add((expense.id, to));

  @override
  Future<void> removeReceipt(Expense expense) async =>
      removedReceipts.add(expense.id);

  @override
  Future<Uint8List> downloadReceipt(ExpenseReceipt receipt) async =>
      Uint8List.fromList([1, 2, 3]);
}
