import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/leave_allowance.dart';
import '../domain/leave_day.dart';
import '../domain/leave_repository.dart';

/// Stores allowances in `users/{uid}/leaveAllowances/{year}` and booked days
/// in `users/{uid}/leaveDays/{yyyy-MM-dd}` (one document per calendar date).
class FirestoreLeaveRepository implements LeaveRepository {
  FirestoreLeaveRepository({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
  }) : _firestore = firestore,
       _auth = auth;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  DocumentReference<Map<String, dynamic>> get _userDocument {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('A signed-in user is required to access leave.');
    }
    return _firestore.collection('users').doc(user.uid);
  }

  CollectionReference<Map<String, dynamic>> get _allowances =>
      _userDocument.collection('leaveAllowances');

  CollectionReference<Map<String, dynamic>> get _days =>
      _userDocument.collection('leaveDays');

  @override
  Stream<LeaveAllowance?> watchAllowance(int year) =>
      _allowances.doc('$year').snapshots().map((snapshot) {
        final data = snapshot.data();
        if (data == null) return null;
        return LeaveAllowance(
          year: year,
          vacationDays: (data['vacationDays'] as num?)?.toDouble() ?? 0,
          rndDays: (data['rndDays'] as num?)?.toDouble() ?? 0,
          carryOverDays: (data['carryOverDays'] as num?)?.toDouble() ?? 0,
        );
      });

  @override
  Future<void> saveAllowance(LeaveAllowance allowance) async {
    if (allowance.vacationDays < 0 ||
        allowance.rndDays < 0 ||
        allowance.carryOverDays < 0) {
      throw ArgumentError('Allowances cannot be negative.');
    }
    await _allowances.doc('${allowance.year}').set({
      'vacationDays': allowance.vacationDays,
      'rndDays': allowance.rndDays,
      'carryOverDays': allowance.carryOverDays,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    }, SetOptions(merge: true));
  }

  @override
  Stream<List<LeaveDay>> watchLeaveDays(int year) => _days
      .where('year', isEqualTo: year)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs.map(_fromDocument).toList()
              ..sort((a, b) => a.date.compareTo(b.date)),
      );

  @override
  Future<void> bookDays({
    required LeaveType type,
    required List<DateTime> dates,
    String? note,
  }) async {
    if (dates.isEmpty) {
      throw ArgumentError.value(dates, 'dates', 'Select at least one day.');
    }
    final now = Timestamp.fromDate(DateTime.now());
    final normalizedNote = _normalize(note);
    final batch = _firestore.batch();
    for (final value in dates.map(dateOnly).toSet()) {
      batch.set(
        _days.doc(leaveDayId(value)),
        leaveDayData(value, type: type, note: normalizedNote, now: now),
      );
    }
    await batch.commit();
  }

  /// Firestore data for a booked day; shared with the timesheet archive,
  /// which books imported leave in its own batch.
  static Map<String, Object?> leaveDayData(
    DateTime date, {
    required LeaveType type,
    required Timestamp now,
    String? note,
    String? importId,
  }) {
    final day = dateOnly(date);
    return {
      'date': Timestamp.fromDate(day),
      'year': day.year,
      'type': type.storageValue,
      'note': note,
      'importId': importId,
      'createdAt': now,
      'updatedAt': now,
    };
  }

  @override
  Future<void> removeDay(DateTime date) =>
      _days.doc(leaveDayId(dateOnly(date))).delete();

  LeaveDay _fromDocument(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    return LeaveDay(
      id: doc.id,
      date: dateOnly((data['date'] as Timestamp).toDate()),
      type: LeaveType.fromStorageValue(data['type'] as String?),
      note: data['note'] as String?,
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      updatedAt: (data['updatedAt'] as Timestamp).toDate(),
      importId: data['importId'] as String?,
    );
  }

  String? _normalize(String? value) {
    final normalized = value?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }
}
