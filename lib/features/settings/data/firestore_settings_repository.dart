import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/settings_repository.dart';
import '../domain/user_settings.dart';

class FirestoreSettingsRepository implements SettingsRepository {
  FirestoreSettingsRepository({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
  }) : _firestore = firestore,
       _auth = auth;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  DocumentReference<Map<String, dynamic>> get _document {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('A signed-in user is required to access settings.');
    }
    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('preferences')
        .doc('settings');
  }

  @override
  Stream<UserSettings> watchSettings() => _document.snapshots().map(
    (snapshot) => UserSettings.fromMap(snapshot.data()),
  );

  @override
  Future<void> saveSettings(UserSettings settings) async {
    if (settings.workingDays.isEmpty) {
      throw ArgumentError('Select at least one working day.');
    }
    if (settings.hoursPerDay <= 0 || settings.hoursPerDay > 24) {
      throw ArgumentError.value(
        settings.hoursPerDay,
        'hoursPerDay',
        'Must be between 0 and 24.',
      );
    }
    if (settings.weeklyHours < 0 || settings.weeklyHours > 168) {
      throw ArgumentError.value(
        settings.weeklyHours,
        'weeklyHours',
        'Must be between 0 and 168.',
      );
    }
    if (settings.reminderMinute < 0 || settings.reminderMinute >= 24 * 60) {
      throw ArgumentError.value(settings.reminderMinute, 'reminderMinute');
    }
    final now = Timestamp.fromDate(DateTime.now());
    await _document.set({
      ...settings.toMap(),
      'updatedAt': now,
    }, SetOptions(merge: true));
  }
}
