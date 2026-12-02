/// A timesheet generated from Tempo's data and stored in the archive.
class GeneratedTimesheet {
  const GeneratedTimesheet({
    required this.fileId,
    required this.fileName,
    required this.storagePath,
  });

  /// Id of its `timesheetFiles` record.
  final String fileId;
  final String fileName;
  final String storagePath;
}

class TimesheetGenerationException implements Exception {
  const TimesheetGenerationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Fills the (private, server-side) timesheet template with a month of
/// hours for one assignment. Implemented by the `generateTimesheet` Cloud
/// Function; throws [TimesheetGenerationException] on failure.
abstract interface class TimesheetGenerator {
  Future<GeneratedTimesheet> generate({
    required DateTime month,
    required String assignmentId,
  });
}
