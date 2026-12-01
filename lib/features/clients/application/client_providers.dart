import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/firebase_auth_service.dart';
import '../data/firestore_client_repository.dart';
import '../domain/client.dart';
import '../domain/client_repository.dart';

final firebaseFirestoreProvider = Provider<FirebaseFirestore>((ref) {
  return FirebaseFirestore.instance;
});

final clientRepositoryProvider = Provider<ClientRepository>((ref) {
  return FirestoreClientRepository(
    firestore: ref.watch(firebaseFirestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
  );
});

final clientsProvider = StreamProvider.autoDispose<List<Client>>((ref) {
  return ref.watch(clientRepositoryProvider).watchAll();
});
