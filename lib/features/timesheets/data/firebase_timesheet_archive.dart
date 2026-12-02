import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../leave/data/firestore_leave_repository.dart';
import '../../leave/domain/leave_day.dart';
import '../../time_tracking/data/firestore_time_entry_repository.dart';
import '../domain/timesheet_archive.dart';
import '../domain/timesheet_file.dart';

const xlsxContentType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Largest file the Storage rules accept.
const maxTimesheetFileBytes = 10 * 1024 * 1024;

/// Files in Cloud Storage (`users/{uid}/timesheets/…`), records in
/// `users/{uid}/timesheetFiles`.
class FirebaseTimesheetArchive implements TimesheetArchive {
  FirebaseTimesheetArchive({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
    required FirebaseStorage storage,
  }) : _firestore = firestore,
       _auth = auth,
       _storage = storage;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final FirebaseStorage _storage;

  String get _uid {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('A signed-in user is required to access timesheets.');
    }
    return user.uid;
  }

  DocumentReference<Map<String, dynamic>> get _user =>
      _firestore.collection('users').doc(_uid);

  CollectionReference<Map<String, dynamic>> get _files =>
      _user.collection('timesheetFiles');

  @override
  Stream<List<TimesheetFile>> watchFiles(DateTime month) => _files
      .where('month', isEqualTo: monthKey(month))
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs.map(_fromDocument).toList()
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      );

  @override
  Future<String> uploadImport({
    required DateTime month,
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (bytes.length >= maxTimesheetFileBytes) {
      throw ArgumentError.value(
        bytes.length,
        'bytes',
        'Timesheets must be smaller than 10 MB.',
      );
    }
    final path = importStoragePath(
      uid: _uid,
      month: month,
      fileName: fileName,
      uploadedAt: DateTime.now(),
    );
    await _storage
        .ref(path)
        .putData(bytes, SettableMetadata(contentType: xlsxContentType));
    return path;
  }

  @override
  Future<String> commitImport(ImportCommit commit) async {
    if (commit.writeCount > 450) {
      throw ArgumentError(
        'This import needs ${commit.writeCount} writes; split it up.',
      );
    }
    final now = Timestamp.fromDate(DateTime.now());
    final entries = _user.collection('timeEntries');
    final leaveDays = _user.collection('leaveDays');
    final fileRef = _files.doc();
    final batch = _firestore.batch();

    batch.set(fileRef, {
      'kind': 'imported',
      'status': 'active',
      'month': monthKey(commit.month),
      'fileName': commit.fileName,
      'storagePath': commit.storagePath,
      'size': commit.size,
      'sha256': commit.sha256,
      'importerId': commit.importerId,
      'entryCount': commit.entries.length,
      'leaveDayCount': commit.leaveDates.length,
      'replaces': commit.replaces?.id,
      'createdAt': now,
      'updatedAt': now,
    });
    final replaced = commit.replaces;
    if (replaced != null) {
      batch.update(_files.doc(replaced.id), {
        'status': 'superseded',
        'supersededBy': fileRef.id,
        'supersededAt': now,
        'updatedAt': now,
      });
    }
    for (final id in commit.entryIdsToDelete) {
      batch.delete(entries.doc(id));
    }
    for (final date in commit.leaveDatesToDelete) {
      batch.delete(leaveDays.doc(leaveDayId(date)));
    }
    for (final entry in commit.entries) {
      batch.set(
        entries.doc(),
        FirestoreTimeEntryRepository.newEntryData(
          entry,
          now: now,
          importId: fileRef.id,
        ),
      );
    }
    for (final MapEntry(key: date, value: hours) in commit.leaveHours.entries) {
      batch.set(
        leaveDays.doc(leaveDayId(date)),
        FirestoreLeaveRepository.leaveDayData(
          date,
          type: LeaveType.vacation,
          hours: hours,
          now: now,
          note: 'Imported from ${commit.fileName}',
          importId: fileRef.id,
        ),
      );
    }
    await batch.commit();
    return fileRef.id;
  }

  @override
  Future<Uint8List> download(String storagePath) async {
    final bytes = await _storage
        .ref(storagePath)
        .getData(maxTimesheetFileBytes);
    if (bytes == null) throw StateError('$storagePath is empty.');
    return bytes;
  }

  TimesheetFile _fromDocument(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final month = DateTime.parse('${data['month']}-01');
    return TimesheetFile(
      id: doc.id,
      kind: TimesheetFileKind.fromStorageValue(data['kind']),
      month: month,
      fileName: data['fileName'] as String? ?? 'timesheet.xlsx',
      storagePath: data['storagePath'] as String,
      size: (data['size'] as num?)?.toInt() ?? 0,
      sha256: data['sha256'] as String? ?? '',
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      status: TimesheetFileStatus.fromStorageValue(data['status']),
      importerId: data['importerId'] as String?,
      entryCount: (data['entryCount'] as num?)?.toInt() ?? 0,
      leaveDayCount: (data['leaveDayCount'] as num?)?.toInt() ?? 0,
      supersededAt: (data['supersededAt'] as Timestamp?)?.toDate(),
      assignmentId: data['assignmentId'] as String?,
    );
  }
}
