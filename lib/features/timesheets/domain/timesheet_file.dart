import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:intl/intl.dart';

enum TimesheetFileKind {
  imported,
  exported;

  static TimesheetFileKind fromStorageValue(Object? value) =>
      value == 'exported' ? exported : imported;
}

enum TimesheetFileStatus {
  /// The month's current import (or a generated export).
  active,

  /// An import that was replaced by a later import of the same month. The
  /// file stays in the archive; its entries were removed.
  superseded;

  static TimesheetFileStatus fromStorageValue(Object? value) =>
      value == 'superseded' ? superseded : active;
}

/// A timesheet file kept in the archive, recorded in
/// `users/{uid}/timesheetFiles/{id}`; the bytes live in Cloud Storage.
class TimesheetFile {
  const TimesheetFile({
    required this.id,
    required this.kind,
    required this.month,
    required this.fileName,
    required this.storagePath,
    required this.size,
    required this.sha256,
    required this.createdAt,
    this.status = TimesheetFileStatus.active,
    this.importerId,
    this.entryCount = 0,
    this.leaveDayCount = 0,
    this.supersededAt,
    this.assignmentId,
  });

  final String id;
  final TimesheetFileKind kind;

  /// First day of the month the timesheet covers.
  final DateTime month;
  final String fileName;
  final String storagePath;
  final int size;

  /// Hex SHA-256 of the file, to spot re-imports of the exact same file.
  final String sha256;
  final DateTime createdAt;
  final TimesheetFileStatus status;

  /// Importer that read it (imports only), e.g. `openvalue`.
  final String? importerId;

  /// Time entries this import created, or a generated timesheet used.
  /// Leave days are imports only.
  final int entryCount;
  final int leaveDayCount;
  final DateTime? supersededAt;

  /// Assignment a generated timesheet was made for (exports only).
  final String? assignmentId;

  bool get isActiveImport =>
      kind == TimesheetFileKind.imported &&
      status == TimesheetFileStatus.active;
}

/// `2026-11` for any date in November 2026.
String monthKey(DateTime month) => DateFormat('yyyy-MM').format(month);

/// Hex SHA-256 of [bytes].
String fileSha256(Uint8List bytes) => sha256.convert(bytes).toString();

/// Storage path for an imported file. The name keeps only safe characters
/// and is prefixed with a timestamp, so every upload gets a new object (the
/// Storage rules forbid overwriting).
String importStoragePath({
  required String uid,
  required DateTime month,
  required String fileName,
  required DateTime uploadedAt,
}) {
  final safeName = fileName
      .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
      .replaceAll(RegExp(r'_+'), '_');
  final stamp = DateFormat("yyyyMMdd'T'HHmmss").format(uploadedAt);
  return 'users/$uid/timesheets/${monthKey(month)}/imported/'
      '$stamp-${safeName.isEmpty ? 'timesheet.xlsx' : safeName}';
}
