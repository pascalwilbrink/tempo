import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../clients/application/client_providers.dart';
import '../../clients/domain/client.dart';
import '../../clients/domain/client_repository.dart';
import '../../auth/data/firebase_auth_service.dart';
import '../data/firestore_work_repository.dart';
import '../domain/assignment.dart';
import '../domain/project.dart';
import '../domain/work_repository.dart';

final workRepositoryProvider = Provider<WorkRepository>((ref) {
  return FirestoreWorkRepository(
    firestore: ref.watch(firebaseFirestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
  );
});

final projectsProvider = StreamProvider.autoDispose<List<Project>>((ref) {
  return ref.watch(workRepositoryProvider).watchProjects();
});

final assignmentsProvider = StreamProvider.autoDispose<List<Assignment>>((ref) {
  return ref.watch(workRepositoryProvider).watchAssignments();
});

final workClientsProvider = StreamProvider.autoDispose<List<Client>>((ref) {
  return ref.watch(clientRepositoryProvider).watchAll();
});
