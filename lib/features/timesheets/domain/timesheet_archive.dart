import 'dart:typed_data';

import '../../time_tracking/domain/time_entry_repository.dart';
import 'timesheet_file.dart';

/// Everything one import writes, committed atomically.
class ImportCommit {
  const ImportCommit({
    required this.month,
    required this.fileName,
    required this.storagePath,
    required this.size,
    required this.sha256,
    required this.importerId,
    required this.entries,
    required this.leaveHours,
    this.replaces,
    this.entryIdsToDelete = const [],
    this.leaveDatesToDelete = const [],
  });

  final DateTime month;
  final String fileName;
  final String storagePath;
  final int size;
  final String sha256;
  final String importerId;

  /// Entries to create; each gets the new file's id as `importId`.
  final List<NewTimeEntry> entries;

  /// Dates to book as vacation with their hours, with the new file's id as
  /// `importId`.
  final Map<DateTime, double> leaveHours;

  /// The days of [leaveHours], in date order.
  List<DateTime> get leaveDates => leaveHours.keys.toList()..sort();

  /// The month's previous import, marked superseded.
  final TimesheetFile? replaces;
  final List<String> entryIdsToDelete;
  final List<DateTime> leaveDatesToDelete;

  /// Firestore writes this commit needs (a batch allows 500).
  int get writeCount =>
      1 +
      (replaces == null ? 0 : 1) +
      entries.length +
      leaveDates.length +
      entryIdsToDelete.length +
      leaveDatesToDelete.length;
}

/// The archive of imported (and later exported) timesheet files.
abstract interface class TimesheetArchive {
  /// Files for the month of [month], newest first.
  Stream<List<TimesheetFile>> watchFiles(DateTime month);

  /// Uploads an imported file; returns its storage path.
  Future<String> uploadImport({
    required DateTime month,
    required String fileName,
    required Uint8List bytes,
  });

  /// Records the upload and applies the import in one batch: creates the
  /// file record and the new entries and leave days, and, when replacing,
  /// deletes the previous import's entries and leave days and marks its
  /// file superseded. Returns the new file's id.
  Future<String> commitImport(ImportCommit commit);

  /// Downloads an archived file (imported or generated) by its path.
  Future<Uint8List> download(String storagePath);
}
