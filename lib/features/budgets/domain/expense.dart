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
