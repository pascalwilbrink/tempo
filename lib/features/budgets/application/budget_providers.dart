import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../auth/data/firebase_auth_service.dart';
import '../../clients/application/client_providers.dart';
import '../data/firebase_budget_repository.dart';
import '../data/gmail_sender.dart';
import '../domain/budget.dart';
import '../domain/budget_repository.dart';
import '../domain/expense.dart';
import 'expense_mailer.dart';

final budgetRepositoryProvider = Provider<BudgetRepository>(
  (ref) => FirebaseBudgetRepository(
    firestore: ref.watch(firebaseFirestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
    storage: FirebaseStorage.instance,
  ),
);

/// All budgets (archived ones too), by name.
final budgetsProvider = StreamProvider.autoDispose<List<Budget>>(
  (ref) => ref.watch(budgetRepositoryProvider).watchBudgets(),
);

/// Expenses dated in a year, newest first.
final expensesProvider = StreamProvider.autoDispose.family<List<Expense>, int>(
  (ref, year) => ref.watch(budgetRepositoryProvider).watchExpenses(year),
);

/// A receipt chosen by the user.
class PickedReceipt {
  const PickedReceipt({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

enum ReceiptSource { file, camera }

/// Picks a receipt: a PDF or image file, or a photo from the camera.
/// `null` when cancelled. Overridden in tests.
typedef ReceiptPicker = Future<PickedReceipt?> Function(ReceiptSource source);

/// Whether this device can take a receipt photo (the Android app).
final receiptCameraAvailableProvider = Provider<bool>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
);

final receiptPickerProvider = Provider<ReceiptPicker>(
  (ref) => (source) async {
    if (source == ReceiptSource.camera) {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 2400,
        imageQuality: 85,
      );
      if (photo == null) return null;
      return PickedReceipt(
        name: 'receipt-${DateTime.now().millisecondsSinceEpoch}.jpg',
        bytes: await photo.readAsBytes(),
      );
    }
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: receiptContentTypes.keys.toList(),
    );
    if (file == null) return null;
    return PickedReceipt(name: file.name, bytes: await file.readAsBytes());
  },
);

/// Sends mail from the user's Gmail (kept for the session, so the Gmail
/// permission is asked at most about once an hour).
final gmailSenderProvider = Provider<GmailSender>(
  (ref) => FirebaseGmailSender(auth: ref.watch(firebaseAuthProvider)),
);

final expenseMailerProvider = Provider<ExpenseMailer>(
  (ref) => ExpenseMailer(
    repository: ref.watch(budgetRepositoryProvider),
    gmail: ref.watch(gmailSenderProvider),
  ),
);
