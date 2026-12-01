import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/firebase_auth_service.dart';
import '../../clients/application/client_providers.dart';
import '../data/firestore_template_repository.dart';
import '../domain/time_entry_template.dart';
import '../domain/template_repository.dart';

final templateRepositoryProvider = Provider<TemplateRepository>((ref) {
  return FirestoreTemplateRepository(
    firestore: ref.watch(firebaseFirestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
  );
});

final templatesProvider =
    StreamProvider.autoDispose<List<TimeEntryTemplate>>((ref) {
      return ref.watch(templateRepositoryProvider).watchTemplates();
    });

final weekdayDefaultsProvider =
    StreamProvider.autoDispose<Map<int, String>>((ref) {
      return ref.watch(templateRepositoryProvider).watchWeekdayDefaults();
    });
