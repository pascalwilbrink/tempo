import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/firebase_auth_service.dart';
import '../../clients/application/client_providers.dart';
import '../data/firestore_time_entry_repository.dart';
import '../domain/time_entry.dart';
import '../domain/time_entry_repository.dart';

final timeEntryRepositoryProvider = Provider<TimeEntryRepository>((ref) {
  return FirestoreTimeEntryRepository(
    firestore: ref.watch(firebaseFirestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
  );
});

final timeEntriesProvider = StreamProvider.autoDispose<List<TimeEntry>>((ref) {
  return ref.watch(timeEntryRepositoryProvider).watchTimeEntries();
});
