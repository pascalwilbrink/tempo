import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/firebase_auth_service.dart';
import '../../clients/application/client_providers.dart';
import '../../leave/application/leave_providers.dart';
import '../../settings/application/settings_providers.dart';
import '../../time_tracking/application/time_tracking_providers.dart';
import '../data/cloud_timesheet_generator.dart';
import '../data/firebase_timesheet_archive.dart';

import '../data/openvalue_timesheet_importer.dart';
import '../domain/timesheet_archive.dart';
import '../domain/timesheet_file.dart';
import '../domain/timesheet_generator.dart';
import '../domain/timesheet_status.dart';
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

/// Whether this platform can generate timesheets. Everywhere while
/// `generateTimesheet` doesn't enforce App Check; set back to `kIsWeb` if
/// it does again (Android has no App Check provider for sideloaded APKs).
final timesheetGenerationAvailableProvider = Provider<bool>((ref) => true);

/// Generates OpenValue timesheets server-side (`generateTimesheet`).
final timesheetGeneratorProvider = Provider<TimesheetGenerator>(
  (ref) => CloudTimesheetGenerator(
    functions: FirebaseFunctions.instanceFor(
      region: CloudTimesheetGenerator.region,
    ),
  ),
);

/// The timesheet the dashboard reports on: last month's while it has hours
/// but no generated timesheet, otherwise this month's. `null` while loading.
final dashboardTimesheetStatusProvider = Provider.autoDispose<TimesheetStatus?>(
  (ref) {
    final now = ref.watch(minuteClockProvider).valueOrNull ?? DateTime.now();
    final entries = ref.watch(timeEntriesProvider).valueOrNull;
    if (entries == null) return null;
    final current = DateTime(now.year, now.month);
    final previous = DateTime(now.year, now.month - 1);

    TimesheetStatus? statusOf(DateTime month) {
      final files = ref.watch(timesheetFilesProvider(month)).valueOrNull;
      if (files == null) return null;
      return TimesheetStatus.compute(
        month: month,
        files: files,
        entries: entries,
        leaveDays:
            ref.watch(leaveDaysProvider(month.year)).valueOrNull ?? const [],
      );
    }

    final last = statusOf(previous);
    if (last != null &&
        last.state == TimesheetState.notGenerated &&
        last.loggedHours > 0) {
      return last;
    }
    return statusOf(current);
  },
);
