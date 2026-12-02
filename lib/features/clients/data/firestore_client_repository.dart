import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/client.dart';
import '../domain/client_repository.dart';

class FirestoreClientRepository implements ClientRepository {
  FirestoreClientRepository({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
  }) : _firestore = firestore,
       _auth = auth;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> get _clients {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('A signed-in user is required to access clients.');
    }

    return _firestore.collection('users').doc(user.uid).collection('clients');
  }

  @override
  Stream<List<Client>> watchAll() {
    return _clients
        .orderBy('name')
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(_fromDocument).toList(growable: false),
        );
  }

  @override
  Future<Client?> getById(String id) async {
    final snapshot = await _clients.doc(id).get();
    if (!snapshot.exists) return null;

    return _fromDocument(snapshot);
  }

  @override
  Future<Client> create({
    required String name,
    String? notes,
    String? email,
  }) async {
    final normalizedEmail = _normalizeEmail(email);
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Client name cannot be empty.');
    }

    final now = DateTime.now();
    final reference = _clients.doc();
    final normalizedNotes = _normalizeNotes(notes);

    await reference.set({
      'name': normalizedName,
      'notes': normalizedNotes,
      'email': normalizedEmail,
      'isArchived': false,
      'createdAt': Timestamp.fromDate(now),
      'updatedAt': Timestamp.fromDate(now),
    });

    return Client(
      id: reference.id,
      name: normalizedName,
      notes: normalizedNotes,
      email: normalizedEmail,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> update(Client client) async {
    final normalizedName = client.name.trim();
    if (normalizedName.isEmpty) {
      throw ArgumentError.value(
        client.name,
        'name',
        'Client name cannot be empty.',
      );
    }

    await _clients.doc(client.id).update({
      'name': normalizedName,
      'notes': _normalizeNotes(client.notes),
      'email': _normalizeEmail(client.email),
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  @override
  Future<void> setArchived(String id, bool archived) => _clients.doc(id).update(
    {'isArchived': archived, 'updatedAt': Timestamp.fromDate(DateTime.now())},
  );

  @override
  Future<void> delete(String id) => _clients.doc(id).delete();

  Client _fromDocument(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data()!;
    return Client(
      id: snapshot.id,
      name: data['name'] as String,
      notes: data['notes'] as String?,
      email: data['email'] as String?,
      isArchived: data['isArchived'] as bool? ?? false,
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      updatedAt: (data['updatedAt'] as Timestamp).toDate(),
    );
  }

  String? _normalizeEmail(String? email) {
    final normalized = email?.trim();
    if (normalized == null || normalized.isEmpty) return null;
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(normalized)) {
      throw ArgumentError.value(email, 'email', 'Enter a valid email address.');
    }
    return normalized;
  }

  String? _normalizeNotes(String? notes) {
    final normalized = notes?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }
}
