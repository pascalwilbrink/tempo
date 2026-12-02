import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/public_holiday.dart';
import '../domain/public_holiday_repository.dart';

/// Stores holidays in `users/{uid}/publicHolidays/{yyyy-MM-dd}`.
class FirestorePublicHolidayRepository implements PublicHolidayRepository {
  FirestorePublicHolidayRepository({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
  }) : _firestore = firestore,
       _auth = auth;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> get _holidays {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('A signed-in user is required to access holidays.');
    }
    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('publicHolidays');
  }

  @override
  Stream<List<PublicHoliday>> watchHolidays(int year) => _holidays
      .where('year', isEqualTo: year)
      .snapshots()
      .map(
        (snapshot) => snapshot.docs.map((doc) {
          final data = doc.data();
          final date = (data['date'] as Timestamp).toDate();
          return PublicHoliday(
            date: DateTime(date.year, date.month, date.day),
            name: data['name'] as String? ?? 'Public holiday',
          );
        }).toList()..sort((a, b) => a.date.compareTo(b.date)),
      );

  @override
  Future<void> saveHolidays(List<PublicHoliday> holidays) async {
    if (holidays.isEmpty) return;
    final now = Timestamp.fromDate(DateTime.now());
    final batch = _firestore.batch();
    for (final holiday in holidays) {
      final name = holiday.name.trim();
      if (name.isEmpty) {
        throw ArgumentError.value(holiday.name, 'name', 'Name is required.');
      }
      final date = DateTime(
        holiday.date.year,
        holiday.date.month,
        holiday.date.day,
      );
      batch.set(_holidays.doc(holiday.id), {
        'date': Timestamp.fromDate(date),
        'year': date.year,
        'name': name,
        'createdAt': now,
        'updatedAt': now,
      });
    }
    await batch.commit();
  }

  @override
  Future<void> removeHoliday(DateTime date) =>
      _holidays.doc(PublicHoliday(date: date, name: '').id).delete();
}
