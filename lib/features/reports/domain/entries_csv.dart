import 'package:intl/intl.dart';

import '../../clients/domain/client.dart';
import '../../time_tracking/domain/time_entry.dart';
import '../../work/domain/assignment.dart';
import '../../work/domain/project.dart';

/// CSV of all completed time entries in [year], oldest first.
String entriesCsv({
  required int year,
  required List<TimeEntry> entries,
  required List<Assignment> assignments,
  required List<Project> projects,
  required List<Client> clients,
}) {
  final assignmentById = {for (final a in assignments) a.id: a};
  final projectById = {for (final p in projects) p.id: p};
  final clientById = {for (final c in clients) c.id: c};
  final date = DateFormat('yyyy-MM-dd');
  final time = DateFormat('HH:mm');

  final rows = <List<Object?>>[
    [
      'Date',
      'Start',
      'End',
      'Hours',
      'Type',
      'Assignment',
      'Project',
      'Client',
      'Billable',
      'Description',
    ],
  ];
  final yearEntries =
      entries
          .where((entry) => entry.startedAt.year == year && !entry.isRunning)
          .toList()
        ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
  for (final entry in yearEntries) {
    final assignment = assignmentById[entry.assignmentId];
    final project = projectById[assignment?.projectId];
    rows.add([
      date.format(entry.startedAt),
      time.format(entry.startedAt),
      time.format(entry.endedAt!),
      (entry.duration.inMinutes / 60).toStringAsFixed(2),
      entry.type.label,
      assignment?.name,
      project?.name,
      clientById[project?.clientId]?.name,
      assignment == null ? null : (assignment.isBillable ? 'yes' : 'no'),
      entry.description,
    ]);
  }
  return '${rows.map((row) => row.map(_field).join(',')).join('\r\n')}\r\n';
}

String _field(Object? value) {
  var text = value?.toString() ?? '';
  // Keep spreadsheets from evaluating user text as a formula.
  if (text.isNotEmpty &&
      '=+-@\t\r'.contains(text[0]) &&
      double.tryParse(text) == null) {
    text = "'$text";
  }
  final needsQuotes = text.contains(RegExp(r'[",\r\n]'));
  return needsQuotes ? '"${text.replaceAll('"', '""')}"' : text;
}
