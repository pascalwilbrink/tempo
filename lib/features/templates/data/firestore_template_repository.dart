import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../time_tracking/domain/time_entry.dart';
import '../domain/time_entry_template.dart';
import '../domain/template_repository.dart';

class FirestoreTemplateRepository implements TemplateRepository {
  FirestoreTemplateRepository({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
  }) : _firestore = firestore,
       _auth = auth;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  DocumentReference<Map<String, dynamic>> get _userDocument {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('A signed-in user is required to access templates.');
    }
    return _firestore.collection('users').doc(user.uid);
  }

  DocumentReference<Map<String, dynamic>> get _defaults =>
      _userDocument.collection('preferences').doc('weekdayDefaults');

  CollectionReference<Map<String, dynamic>> get _templates =>
      _userDocument.collection('timeEntryTemplates');

  @override
  Stream<List<TimeEntryTemplate>> watchTemplates() => _templates
      .orderBy('name')
      .snapshots()
      .map((snapshot) => snapshot.docs.map(_fromDocument).toList());

  @override
  Stream<Map<int, String>> watchWeekdayDefaults() =>
      _defaults.snapshots().map((snapshot) {
        final data = snapshot.data() ?? <String, dynamic>{};
        return {
          for (var weekday = 1; weekday <= 7; weekday++)
            if (data['$weekday'] is String) weekday: data['$weekday'] as String,
        };
      });

  @override
  Future<void> createTemplate({
    required String name,
    required int startMinute,
    required int endMinute,
    required String? notes,
    required String type,
    String? assignmentId,
  }) async {
    final now = FieldValue.serverTimestamp();
    await _templates.add({
      'name': name.trim(),
      'startMinute': startMinute,
      'endMinute': endMinute,
      'notes': _normalize(notes),
      'type': type,
      'assignmentId': assignmentId,
      'createdAt': now,
      'updatedAt': now,
    });
  }

  @override
  Future<void> updateTemplate(TimeEntryTemplate template) async {
    await _templates.doc(template.id).update({
      'name': template.name.trim(),
      'startMinute': template.startMinute,
      'endMinute': template.endMinute,
      'notes': _normalize(template.notes),
      'type': template.type.storageValue,
      'assignmentId': template.assignmentId,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> deleteTemplate(String id) async {
    final defaultsSnapshot = await _defaults.get();
    final defaults = defaultsSnapshot.data() ?? <String, dynamic>{};
    final updates = <String, dynamic>{};
    for (var weekday = 1; weekday <= 7; weekday++) {
      if (defaults['$weekday'] == id) {
        updates['$weekday'] = FieldValue.delete();
      }
    }
    if (updates.isNotEmpty) {
      await _defaults.set(updates, SetOptions(merge: true));
    }
    await _templates.doc(id).delete();
  }

  @override
  Future<void> setWeekdayDefault(int weekday, String? templateId) async {
    if (weekday < 1 || weekday > 7) {
      throw ArgumentError.value(weekday, 'weekday', 'Must be between 1 and 7.');
    }
    await _defaults.set({
      '$weekday': templateId ?? FieldValue.delete(),
    }, SetOptions(merge: true));
  }

  TimeEntryTemplate _fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    return TimeEntryTemplate(
      id: document.id,
      name: data['name'] as String? ?? 'Untitled template',
      startMinute: (data['startMinute'] as num?)?.toInt() ?? 9 * 60,
      endMinute: (data['endMinute'] as num?)?.toInt() ?? 17 * 60,
      notes: data['notes'] as String?,
      type: TimeEntryType.fromStorageValue(data['type'] as String?),
      assignmentId: data['assignmentId'] as String?,
    );
  }

  String? _normalize(String? value) {
    final normalized = value?.trim();
    return normalized?.isEmpty ?? true ? null : normalized;
  }
}
