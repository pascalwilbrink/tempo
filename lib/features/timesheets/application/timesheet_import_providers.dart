import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/openvalue_timesheet_importer.dart';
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
