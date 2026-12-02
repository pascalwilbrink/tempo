/// A receipt file kept with an expense in Cloud Storage.
class ExpenseReceipt {
  const ExpenseReceipt({
    required this.fileName,
    required this.storagePath,
    required this.contentType,
    required this.size,
  });

  final String fileName;
  final String storagePath;
  final String contentType;
  final int size;

  bool get isImage => contentType.startsWith('image/');
}

/// Money spent from a [Budget], in euro cents. It counts towards the year
/// of its [date].
class Expense {
  const Expense({
    required this.id,
    required this.budgetId,
    required this.date,
    required this.amountCents,
    required this.description,
    this.receipt,
    required this.createdAt,
    required this.updatedAt,
    this.emailedAt,
    this.emailedTo,
  });

  final String id;
  final String budgetId;

  /// Local calendar date (midnight).
  final DateTime date;
  final int amountCents;
  final String description;

  /// Optional; can be added later ("Receipt missing" until then).
  final ExpenseReceipt? receipt;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// When it was last emailed (with its receipt), and to whom.
  final DateTime? emailedAt;
  final String? emailedTo;

  bool get wasEmailed => emailedAt != null;

  /// Has a receipt but hasn't been emailed yet.
  bool get readyToSend => receipt != null && !wasEmailed;

  Expense copyWith({ExpenseReceipt? receipt}) => Expense(
    id: id,
    budgetId: budgetId,
    date: date,
    amountCents: amountCents,
    description: description,
    receipt: receipt ?? this.receipt,
    createdAt: createdAt,
    updatedAt: updatedAt,
    emailedAt: emailedAt,
    emailedTo: emailedTo,
  );
}

/// What the expense dialog saves; the repository adds ids and timestamps.
class ExpenseDraft {
  const ExpenseDraft({
    required this.budgetId,
    required this.date,
    required this.amountCents,
    required this.description,
  });

  final String budgetId;
  final DateTime date;
  final int amountCents;
  final String description;
}

/// Receipt types accepted (and allowed by the Storage rules).
const receiptContentTypes = {
  'pdf': 'application/pdf',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'heic': 'image/heic',
  'webp': 'image/webp',
};

/// Largest receipt accepted (the Storage rules allow up to 10 MB).
const maxReceiptBytes = 10 * 1024 * 1024;

/// Content type for a receipt file name, or `null` when not accepted.
String? receiptContentType(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot < 0) return null;
  return receiptContentTypes[fileName.substring(dot + 1).toLowerCase()];
}
