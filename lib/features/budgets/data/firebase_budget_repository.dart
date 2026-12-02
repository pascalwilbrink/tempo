import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:intl/intl.dart';

import '../domain/budget.dart';
import '../domain/budget_repository.dart';
import '../domain/expense.dart';

/// Budgets in `users/{uid}/budgets` (amounts per year in an `amounts` map,
/// keyed by year), expenses in `users/{uid}/expenses` (queried by an int
/// `year`), receipts in Storage under `users/{uid}/receipts/{expenseId}/`.
class FirebaseBudgetRepository implements BudgetRepository {
  FirebaseBudgetRepository({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
    required FirebaseStorage storage,
  }) : _firestore = firestore,
       _auth = auth,
       _storage = storage;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final FirebaseStorage _storage;

  String get _uid {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('A signed-in user is required to access budgets.');
    }
    return user.uid;
  }

  DocumentReference<Map<String, dynamic>> get _user =>
      _firestore.collection('users').doc(_uid);

  CollectionReference<Map<String, dynamic>> get _budgets =>
      _user.collection('budgets');

  CollectionReference<Map<String, dynamic>> get _expenses =>
      _user.collection('expenses');

  static Timestamp _now() => Timestamp.fromDate(DateTime.now());

  static String _requiredName(String name) {
    final value = name.trim();
    if (value.isEmpty) throw ArgumentError('Enter a name.');
    return value;
  }

  static String? _optional(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  static void _checkAmount(int? cents) {
    if (cents != null && cents < 0) {
      throw ArgumentError('Amounts cannot be negative.');
    }
  }

  @override
  Stream<List<Budget>> watchBudgets() => _budgets.snapshots().map((snapshot) {
    final budgets = snapshot.docs.map(budgetFromData).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return budgets;
  });

  /// Reads a budget document.
  static Budget budgetFromData(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const {};
    final amounts = <int, int>{};
    (data['amounts'] as Map<String, dynamic>? ?? const {}).forEach((
      year,
      value,
    ) {
      final parsedYear = int.tryParse(year);
      if (parsedYear != null && value is num) {
        amounts[parsedYear] = value.toInt();
      }
    });
    return Budget(
      id: doc.id,
      name: data['name'] as String? ?? 'Budget',
      description: data['description'] as String?,
      amounts: amounts,
      hasLimit: data['hasLimit'] as bool? ?? true,
      isArchived: data['isArchived'] as bool? ?? false,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2000),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate() ?? DateTime(2000),
    );
  }

  @override
  Future<String> createBudget({
    required String name,
    String? description,
    required int year,
    required int? amountCents,
  }) async {
    _checkAmount(amountCents);
    final now = _now();
    final doc = await _budgets.add({
      'name': _requiredName(name),
      'description': _optional(description),
      'amounts': {'$year': ?amountCents},
      'hasLimit': amountCents != null,
      'isArchived': false,
      'createdAt': now,
      'updatedAt': now,
    });
    return doc.id;
  }

  @override
  Future<void> updateBudget(
    Budget budget, {
    required String name,
    String? description,
    required int year,
    required int? amountCents,
  }) {
    _checkAmount(amountCents);
    return _budgets.doc(budget.id).update({
      'name': _requiredName(name),
      'description': _optional(description),
      'hasLimit': amountCents != null,
      'amounts.$year': ?amountCents,
      'updatedAt': _now(),
    });
  }

  @override
  Future<void> setArchived(Budget budget, {required bool archived}) => _budgets
      .doc(budget.id)
      .update({'isArchived': archived, 'updatedAt': _now()});

  @override
  Stream<List<Expense>> watchExpenses(int year) => _expenses
      .where('year', isEqualTo: year)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs.map(_expenseFromDocument).toList()
              ..sort((a, b) => b.date.compareTo(a.date)),
      );

  Expense _expenseFromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    final receipt = data['receipt'] as Map<String, dynamic>?;
    return Expense(
      id: doc.id,
      budgetId: data['budgetId'] as String? ?? '',
      date: (data['date'] as Timestamp).toDate(),
      amountCents: (data['amountCents'] as num?)?.toInt() ?? 0,
      description: data['description'] as String? ?? '',
      receipt: receipt == null
          ? null
          : ExpenseReceipt(
              fileName: receipt['fileName'] as String? ?? 'receipt',
              storagePath: receipt['storagePath'] as String,
              contentType:
                  receipt['contentType'] as String? ??
                  'application/octet-stream',
              size: (receipt['size'] as num?)?.toInt() ?? 0,
            ),
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      updatedAt: (data['updatedAt'] as Timestamp).toDate(),
      emailedAt: (data['emailedAt'] as Timestamp?)?.toDate(),
      emailedTo: data['emailedTo'] as String?,
    );
  }

  static Map<String, Object?> _draftData(ExpenseDraft draft) {
    if (draft.budgetId.isEmpty) throw ArgumentError('Choose a budget.');
    if (draft.amountCents <= 0) {
      throw ArgumentError('Enter an amount above zero.');
    }
    final day = DateTime(draft.date.year, draft.date.month, draft.date.day);
    return {
      'budgetId': draft.budgetId,
      'date': Timestamp.fromDate(day),
      'year': day.year,
      'amountCents': draft.amountCents,
      'description': _requiredName(draft.description),
    };
  }

  @override
  Future<String> createExpense(ExpenseDraft draft) async {
    final now = _now();
    final doc = await _expenses.add({
      ..._draftData(draft),
      'receipt': null,
      'createdAt': now,
      'updatedAt': now,
    });
    return doc.id;
  }

  @override
  Future<void> updateExpense(Expense expense, ExpenseDraft draft) => _expenses
      .doc(expense.id)
      .update({..._draftData(draft), 'updatedAt': _now()});

  @override
  Future<void> deleteExpense(Expense expense) async {
    await _expenses.doc(expense.id).delete();
    await _deleteFile(expense.receipt);
  }

  /// Storage path for a receipt; timestamped, so a replacement is a new
  /// object and the old one can be removed after the record points to it.
  static String receiptStoragePath({
    required String uid,
    required String expenseId,
    required String fileName,
    required DateTime uploadedAt,
  }) {
    final safeName = fileName
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final stamp = DateFormat("yyyyMMdd'T'HHmmss").format(uploadedAt);
    return 'users/$uid/receipts/$expenseId/$stamp-$safeName';
  }

  @override
  Future<ExpenseReceipt> attachReceipt(
    Expense expense, {
    required String fileName,
    required Uint8List bytes,
  }) async {
    final contentType = receiptContentType(fileName);
    if (contentType == null) {
      throw ArgumentError('Use a PDF or an image (JPG, PNG, HEIC, WebP).');
    }
    if (bytes.length > maxReceiptBytes) {
      throw ArgumentError('Receipts can be at most 10 MB.');
    }
    final path = receiptStoragePath(
      uid: _uid,
      expenseId: expense.id,
      fileName: fileName,
      uploadedAt: DateTime.now(),
    );
    await _storage
        .ref(path)
        .putData(bytes, SettableMetadata(contentType: contentType));
    final receipt = ExpenseReceipt(
      fileName: fileName,
      storagePath: path,
      contentType: contentType,
      size: bytes.length,
    );
    await _expenses.doc(expense.id).update({
      'receipt': {
        'fileName': receipt.fileName,
        'storagePath': receipt.storagePath,
        'contentType': receipt.contentType,
        'size': receipt.size,
      },
      'updatedAt': _now(),
    });
    await _deleteFile(expense.receipt);
    return receipt;
  }

  @override
  Future<void> markEmailed(
    Expense expense, {
    required String to,
    required String messageId,
  }) => _expenses.doc(expense.id).update({
    'emailedAt': _now(),
    'emailedTo': to,
    'gmailMessageId': messageId,
  });

  @override
  Future<void> removeReceipt(Expense expense) async {
    await _expenses.doc(expense.id).update({
      'receipt': null,
      'updatedAt': _now(),
    });
    await _deleteFile(expense.receipt);
  }

  Future<void> _deleteFile(ExpenseReceipt? receipt) async {
    if (receipt == null) return;
    try {
      await _storage.ref(receipt.storagePath).delete();
    } on FirebaseException catch (error) {
      // Already gone is fine; the record no longer points to it.
      if (error.code != 'object-not-found') rethrow;
    }
  }

  @override
  Future<Uint8List> downloadReceipt(ExpenseReceipt receipt) async {
    final bytes = await _storage
        .ref(receipt.storagePath)
        .getData(maxReceiptBytes);
    if (bytes == null) throw StateError('${receipt.fileName} is empty.');
    return bytes;
  }
}
