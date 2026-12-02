import 'dart:typed_data';

import 'imported_timesheet.dart';

/// Reads a timesheet file in a specific (e.g. employer-specific) format.
abstract interface class TimesheetImporter {
  /// Stable identifier, e.g. `openvalue`.
  String get id;

  /// Human-readable name shown when choosing an importer.
  String get displayName;

  /// File extensions this importer accepts, without the dot (e.g. `xlsx`).
  List<String> get fileExtensions;

  /// Whether [bytes] look like a file this importer understands.
  /// Must not throw.
  bool canImport(Uint8List bytes);

  /// Parses [bytes]. Throws [TimesheetImportException] when the file cannot
  /// be read as this format.
  ImportedTimesheet import(Uint8List bytes);
}

class TimesheetImportException implements Exception {
  const TimesheetImportException(this.message);

  final String message;

  @override
  String toString() => message;
}
