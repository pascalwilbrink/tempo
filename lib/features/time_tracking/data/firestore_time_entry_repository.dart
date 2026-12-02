import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/time_entry.dart';
import '../domain/time_entry_repository.dart';

class FirestoreTimeEntryRepository implements TimeEntryRepository {
  FirestoreTimeEntryRepository({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
  }) : _firestore = firestore,
       _auth = auth;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> get _entries => _userCollection;

  CollectionReference<Map<String, dynamic>> get _userCollection {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('A signed-in user is required to access time entries.');
    }
    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('timeEntries');
  }

  @override
  Stream<List<TimeEntry>> watchTimeEntries() => _entries
      .orderBy('startedAt', descending: true)
      .snapshots()
      .map((snapshot) => snapshot.docs.map(_fromDocument).toList());

  @override
  Future<TimeEntry> startTimer({
    required String assignmentId,
    String? description,
    DateTime? startedAt,
  }) async {
    final running = await _entries
        .where('endedAt', isNull: true)
        .limit(1)
        .get();
    if (running.docs.isNotEmpty) {
      throw StateError(
        'A timer is already running. Stop it before starting another.',
      );
    }
    final start = startedAt ?? DateTime.now();
    final now = DateTime.now();
    final reference = _entries.doc();
    final normalizedDescription = _normalize(description);
    await reference.set({
      'assignmentId': assignmentId,
      'startedAt': Timestamp.fromDate(start),
      'endedAt': null,
      'description': normalizedDescription,
      'type': TimeEntryType.worked.storageValue,
      'createdAt': Timestamp.fromDate(now),
      'updatedAt': Timestamp.fromDate(now),
    });
    return TimeEntry(
      id: reference.id,
      assignmentId: assignmentId,
      startedAt: start,
      description: normalizedDescription,
      type: TimeEntryType.worked,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> stopTimer(String id, {DateTime? endedAt}) async {
    final end = endedAt ?? DateTime.now();
    final snapshot = await _entries.doc(id).get();
    if (!snapshot.exists) {
      throw StateError('The running time entry no longer exists.');
    }
    final start = (snapshot.data()!['startedAt'] as Timestamp).toDate();
    if (!end.isAfter(start)) {
      throw ArgumentError.value(end, 'endedAt', 'End must be after start.');
    }
    await _entries.doc(id).update({
      'endedAt': Timestamp.fromDate(end),
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  @override
  Future<TimeEntry> createTimeEntry({
    required String assignmentId,
    required DateTime startedAt,
    required DateTime endedAt,
    String? description,
    TimeEntryType type = TimeEntryType.worked,
  }) async {
    if (!endedAt.isAfter(startedAt)) {
      throw ArgumentError.value(endedAt, 'endedAt', 'End must be after start.');
    }
    final now = DateTime.now();
    final reference = _entries.doc();
    final normalizedDescription = _normalize(description);
    await reference.set({
      'assignmentId': assignmentId,
      'startedAt': Timestamp.fromDate(startedAt),
      'endedAt': Timestamp.fromDate(endedAt),
      'description': normalizedDescription,
      'type': type.storageValue,
      'createdAt': Timestamp.fromDate(now),
      'updatedAt': Timestamp.fromDate(now),
    });
    return TimeEntry(
      id: reference.id,
      assignmentId: assignmentId,
      startedAt: startedAt,
      endedAt: endedAt,
      description: normalizedDescription,
      type: type,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> updateTimeEntry(TimeEntry entry) async {
    final endedAt = entry.endedAt;
    if (endedAt == null) {
      throw ArgumentError.value(
        entry.endedAt,
        'endedAt',
        'Only completed entries can be edited.',
      );
    }
    if (!endedAt.isAfter(entry.startedAt)) {
      throw ArgumentError.value(endedAt, 'endedAt', 'End must be after start.');
    }
    await _entries.doc(entry.id).update({
      'assignmentId': entry.assignmentId,
      'startedAt': Timestamp.fromDate(entry.startedAt),
      'endedAt': Timestamp.fromDate(endedAt),
      'description': _normalize(entry.description),
      'type': entry.type.storageValue,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  @override
  Future<void> createTimeEntries(List<NewTimeEntry> entries) async {
    if (entries.isEmpty) return;
    if (entries.length > 450) {
      throw ArgumentError.value(
        entries.length,
        'entries',
        'At most 450 entries can be created at once.',
      );
    }
    for (final entry in entries) {
      if (!entry.endedAt.isAfter(entry.startedAt)) {
        throw ArgumentError.value(
          entry.endedAt,
          'endedAt',
          'End must be after start.',
        );
      }
    }
    final now = Timestamp.fromDate(DateTime.now());
    final batch = _firestore.batch();
    for (final entry in entries) {
      batch.set(_entries.doc(), newEntryData(entry, now: now));
    }
    await batch.commit();
  }

  @override
  Future<void> deleteTimeEntry(String id) => _entries.doc(id).delete();

  TimeEntry _fromDocument(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    return TimeEntry(
      id: doc.id,
      assignmentId: data['assignmentId'] as String,
      startedAt: (data['startedAt'] as Timestamp).toDate(),
      endedAt: (data['endedAt'] as Timestamp?)?.toDate(),
      description: data['description'] as String?,
      type: TimeEntryType.fromStorageValue(data['type'] as String?),
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      updatedAt: (data['updatedAt'] as Timestamp).toDate(),
      importId: data['importId'] as String?,
    );
  }

  /// Firestore data for a new completed entry; shared with the timesheet
  /// archive, which writes entries in its own batch.
  static Map<String, Object?> newEntryData(
    NewTimeEntry entry, {
    required Timestamp now,
    String? importId,
  }) {
    final description = entry.description?.trim();
    return {
      'assignmentId': entry.assignmentId,
      'startedAt': Timestamp.fromDate(entry.startedAt),
      'endedAt': Timestamp.fromDate(entry.endedAt),
      'description': description == null || description.isEmpty
          ? null
          : description,
      'type': entry.type.storageValue,
      'importId': importId,
      'createdAt': now,
      'updatedAt': now,
    };
  }

  String? _normalize(String? value) {
    final normalized = value?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }
}
