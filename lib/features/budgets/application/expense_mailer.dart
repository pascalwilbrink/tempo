import '../data/gmail_sender.dart';
import '../domain/budget_repository.dart';
import '../domain/expense.dart';
import '../domain/expense_email_template.dart';
import '../domain/expense_mail.dart';

/// Emails an expense with its receipt from the user's Gmail and records
/// it on the expense.
class ExpenseMailer {
  const ExpenseMailer({
    required BudgetRepository repository,
    required GmailSender gmail,
  }) : _repository = repository,
       _gmail = gmail;

  final BudgetRepository _repository;
  final GmailSender _gmail;

  /// Sends [expense] to [to]. Call it from the user's click: on web the
  /// Gmail permission popup must open before anything else is awaited.
  Future<void> send(
    Expense expense, {
    required String to,
    required String budgetName,
    ExpenseEmailTemplate template = ExpenseEmailTemplate.defaults,
  }) async {
    final receipt = expense.receipt;
    if (receipt == null) {
      throw ArgumentError('Add a receipt before emailing the expense.');
    }
    await _gmail.authorize();
    final bytes = await _repository.downloadReceipt(receipt);
    final mail = ExpenseMail.forExpense(
      to: to,
      expense: expense,
      budgetName: budgetName,
      receiptBytes: bytes,
      template: template,
    );
    final id = await _gmail.send(mail.toGmailRaw());
    await _repository.markEmailed(expense, to: to, messageId: id);
  }
}
