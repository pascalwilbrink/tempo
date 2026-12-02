import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/firebase_auth_service.dart';
import '../../clients/application/client_providers.dart';
import '../data/cloud_timesheet_generator.dart';
import '../data/firebase_timesheet_archive.dart';

import '../data/openvalue_timesheet_importer.dart';
import '../domain/timesheet_archive.dart';
import '../domain/timesheet_file.dart';
import '../domain/timesheet_generator.dart';
import '../domain/timesheet_importer.dart';

/// All available timesheet importers. Add new formats here.
final timesheetImportersProvider = Provider<List<TimesheetImporter>>((ref) {
  return const [OpenValueTimesheetImporter()];
});

/// Picks the first importer that recognises [bytes], or `null` if none does.
TimesheetImporter? detectTimesheetImporter(
  List<TimesheetImporter> importers,
  Uint8List bytes,
) {
  for (final importer in importers) {
    if (importer.canImport(bytes)) return importer;
  }
  return null;
}

final timesheetArchiveProvider = Provider<TimesheetArchive>((ref) {
  return FirebaseTimesheetArchive(
    firestore: ref.watch(firebaseFirestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
    storage: FirebaseStorage.instance,
  );
});

/// Archived files for the month of the given date, newest first.
final timesheetFilesProvider = StreamProvider.autoDispose
    .family<List<TimesheetFile>, DateTime>((ref, month) {
      return ref
          .watch(timesheetArchiveProvider)
          .watchFiles(DateTime(month.year, month.month));
    });

/// Whether this platform can generate timesheets. `generateTimesheet`
/// requires App Check, which Tempo only has on web (see `main.dart`).
final timesheetGenerationAvailableProvider = Provider<bool>((ref) => kIsWeb);

/// Generates OpenValue timesheets server-side (`generateTimesheet`).
final timesheetGeneratorProvider = Provider<TimesheetGenerator>(
  (ref) => CloudTimesheetGenerator(
    functions: FirebaseFunctions.instanceFor(
      region: CloudTimesheetGenerator.region,
    ),
  ),
);
