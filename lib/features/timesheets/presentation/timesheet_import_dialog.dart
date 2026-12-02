import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../clients/domain/client.dart';
import '../../leave/application/leave_providers.dart';
import '../../leave/domain/leave_day.dart';
import '../../time_tracking/application/time_tracking_providers.dart';
import '../../time_tracking/domain/time_entry.dart';
import '../../work/application/work_providers.dart';
import '../../work/domain/assignment.dart';
import '../../work/domain/project.dart';
import '../application/timesheet_import_providers.dart';
import '../domain/imported_timesheet.dart';
import '../domain/timesheet_archive.dart';
import '../domain/timesheet_file.dart';
import '../domain/timesheet_import_plan.dart';
import '../domain/timesheet_importer.dart';
import 'timesheet_styles.dart';

/// A file chosen for import.
class PickedTimesheetFile {
  const PickedTimesheetFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// Summary returned when an import completes.
class TimesheetImportResult {
  const TimesheetImportResult({
    required this.year,
    required this.month,
    required this.entryCount,
    required this.hours,
    required this.leaveDays,
    this.replaced = false,
  });

  final int year;
  final int month;
  final int entryCount;
  final double hours;
  final int leaveDays;

  /// Whether it replaced the month's previous import.
  final bool replaced;
}

Future<PickedTimesheetFile?> _pickWithFilePicker(
  List<String> extensions,
) async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: extensions,
  );
  if (file == null) return null;
  return PickedTimesheetFile(name: file.name, bytes: await file.readAsBytes());
}

/// Opens a file picker limited to the given extensions. Override in tests
/// and previews.
final timesheetFilePickerProvider =
    Provider<Future<PickedTimesheetFile?> Function(List<String> extensions)>(
      (ref) => _pickWithFilePicker,
    );

/// Step-by-step dialog: choose a file, review it, then import it.
class TimesheetImportDialog extends ConsumerStatefulWidget {
  const TimesheetImportDialog({super.key});

  @override
  ConsumerState<TimesheetImportDialog> createState() =>
      _TimesheetImportDialogState();
}

class _TimesheetImportDialogState extends ConsumerState<TimesheetImportDialog> {
  String? _fileName;
  Uint8List? _bytes;
  TimesheetImporter? _importer;
  ImportedTimesheet? _timesheet;
  String? _error;
  bool _busy = false;

  String? _assignmentId;
  TimeOfDay _startTime = const TimeOfDay(hour: 9, minute: 0);
  bool _skipDaysWithEntries = true;
  bool _bookLeave = true;

  Future<void> _chooseFile() async {
    final importers = ref.read(timesheetImportersProvider);
    final extensions = {
      for (final importer in importers) ...importer.fileExtensions,
    }.toList();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await ref.read(timesheetFilePickerProvider)(extensions);
      if (file == null) return;
      final importer = detectTimesheetImporter(importers, file.bytes);
      if (importer == null) {
        setState(
          () => _error =
              '“${file.name}” is not a supported timesheet. Supported: '
              '${importers.map((i) => i.displayName).join(', ')}.',
        );
        return;
      }
      final timesheet = importer.import(file.bytes);
      setState(() {
        _fileName = file.name;
        _bytes = file.bytes;
        _importer = importer;
        _timesheet = timesheet;
        _assignmentId = _suggestAssignment(timesheet);
      });
    } on TimesheetImportException catch (error) {
      setState(() => _error = error.message);
    } catch (error) {
      setState(() => _error = 'Could not open the file: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Matches the sheet's project, then client, against existing work.
  String? _suggestAssignment(ImportedTimesheet timesheet) {
    final assignments = _activeAssignments();
    if (assignments.isEmpty) return null;
    final projects = {
      for (final p in ref.read(projectsProvider).valueOrNull ?? <Project>[])
        p.id: p,
    };
    final clients = {
      for (final c in ref.read(workClientsProvider).valueOrNull ?? <Client>[])
        c.id: c,
    };
    bool same(String? a, String? b) =>
        a != null &&
        b != null &&
        a.trim().toLowerCase() == b.trim().toLowerCase();

    for (final assignment in assignments) {
      if (same(projects[assignment.projectId]?.name, timesheet.projectName)) {
        return assignment.id;
      }
    }
    for (final assignment in assignments) {
      final clientId = projects[assignment.projectId]?.clientId;
      if (same(clients[clientId]?.name, timesheet.clientName)) {
        return assignment.id;
      }
    }
    return assignments.length == 1 ? assignments.single.id : null;
  }

  List<Assignment> _activeAssignments() =>
      (ref.read(assignmentsProvider).valueOrNull ?? <Assignment>[])
          .where((assignment) => !assignment.isArchived)
          .toList();

  DateTime? get _month {
    final timesheet = _timesheet;
    return timesheet == null ? null : DateTime(timesheet.year, timesheet.month);
  }

  /// The month's current import, which this one would replace.
  TimesheetFile? _currentImport() {
    final month = _month;
    if (month == null) return null;
    return (ref.read(timesheetFilesProvider(month)).valueOrNull ?? const [])
        .where((file) => file.isActiveImport)
        .firstOrNull;
  }

  /// The same bytes imported before for this month, if any.
  TimesheetFile? _sameFileImported() {
    final month = _month;
    final bytes = _bytes;
    if (month == null || bytes == null) return null;
    final hash = fileSha256(bytes);
    return (ref.read(timesheetFilesProvider(month)).valueOrNull ?? const [])
        .where((file) => file.sha256 == hash)
        .firstOrNull;
  }

  TimesheetImportPlan? _plan() {
    final timesheet = _timesheet;
    final assignmentId = _assignmentId;
    if (timesheet == null || assignmentId == null) return null;
    return TimesheetImportPlan.build(
      timesheet: timesheet,
      assignmentId: assignmentId,
      existingEntries:
          ref.read(timeEntriesProvider).valueOrNull ?? const <TimeEntry>[],
      startMinute: _startTime.hour * 60 + _startTime.minute,
      skipDaysWithEntries: _skipDaysWithEntries,
      replacing: _currentImport(),
      existingLeave:
          ref.read(leaveDaysProvider(timesheet.year)).valueOrNull ??
          const <LeaveDay>[],
    );
  }

  Future<void> _import() async {
    final plan = _plan();
    final timesheet = _timesheet;
    final bytes = _bytes;
    final importer = _importer;
    final month = _month;
    if (plan == null ||
        timesheet == null ||
        bytes == null ||
        importer == null ||
        month == null) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final archive = ref.read(timesheetArchiveProvider);
      final bookLeave = _bookLeave && plan.leaveDates.isNotEmpty;
      // Upload first: if the commit then fails, only an unused file is left
      // in the archive, never entries pointing at a missing file.
      final storagePath = await archive.uploadImport(
        month: month,
        fileName: _fileName ?? 'timesheet.xlsx',
        bytes: bytes,
      );
      await archive.commitImport(
        ImportCommit(
          month: month,
          fileName: _fileName ?? 'timesheet.xlsx',
          storagePath: storagePath,
          size: bytes.length,
          sha256: fileSha256(bytes),
          importerId: importer.id,
          entries: plan.entries,
          leaveHours: bookLeave ? plan.leaveHours : const {},
          replaces: plan.replaces,
          entryIdsToDelete: [for (final e in plan.entriesToRemove) e.id],
          leaveDatesToDelete: plan.leaveDatesToRemove,
        ),
      );
      if (!mounted) return;
      Navigator.pop(
        context,
        TimesheetImportResult(
          year: timesheet.year,
          month: timesheet.month,
          entryCount: plan.entries.length,
          hours: plan.totalHours,
          leaveDays: bookLeave ? plan.leaveDates.length : 0,
          replaced: plan.replaces != null,
        ),
      );
    } catch (error) {
      setState(() {
        _busy = false;
        _error = 'Import failed: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep the lists used for matching and duplicate checks subscribed.
    ref.watch(assignmentsProvider);
    ref.watch(projectsProvider);
    ref.watch(workClientsProvider);
    ref.watch(timeEntriesProvider);
    final month = _month;
    if (month != null) {
      ref.watch(timesheetFilesProvider(month));
      ref.watch(leaveDaysProvider(month.year));
    }

    final timesheet = _timesheet;
    return AlertDialog(
      title: Text(timesheet == null ? 'Import timesheet' : 'Review import'),
      content: SizedBox(
        width: 620,
        child: timesheet == null ? _buildPickStep() : _buildReview(timesheet),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (timesheet != null) ...[
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _timesheet = null;
                    _error = null;
                  }),
            child: const Text('Choose another file'),
          ),
          Builder(
            builder: (context) {
              final plan = _plan();
              final enabled = !_busy && plan != null && plan.entries.isNotEmpty;
              return FilledButton(
                onPressed: enabled ? _import : null,
                child: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        plan == null || plan.entries.isEmpty
                            ? 'Import'
                            : 'Import ${plan.entries.length} '
                                  'entr${plan.entries.length == 1 ? 'y' : 'ies'}',
                      ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildPickStep() {
    final importers = ref.watch(timesheetImportersProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: _busy ? null : _chooseFile,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
            decoration: BoxDecoration(
              color: const Color(0xFFFAF9FF),
              border: Border.all(color: const Color(0xFFE4E1FB)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                _busy
                    ? const SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Icon(
                        Icons.upload_file_outlined,
                        size: 32,
                        color: tsPurple,
                      ),
                const SizedBox(height: 12),
                const Text(
                  'Choose a timesheet file',
                  style: TextStyle(fontWeight: FontWeight.w700, color: tsInk),
                ),
                const SizedBox(height: 6),
                const Text(
                  'You can review everything before it is added.',
                  style: TextStyle(fontSize: 12, color: tsMuted),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'SUPPORTED FORMATS',
          style: TextStyle(
            fontSize: 9,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
            color: tsMuted,
          ),
        ),
        const SizedBox(height: 8),
        for (final importer in importers)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                const Icon(
                  Icons.table_chart_outlined,
                  size: 16,
                  color: tsMuted,
                ),
                const SizedBox(width: 8),
                Text(
                  importer.displayName,
                  style: const TextStyle(fontSize: 12, color: tsInk),
                ),
                const SizedBox(width: 6),
                Text(
                  importer.fileExtensions.map((e) => '.$e').join(', '),
                  style: const TextStyle(fontSize: 11, color: tsMuted),
                ),
              ],
            ),
          ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          _Notice(icon: Icons.error_outline, color: tsDanger, text: _error!),
        ],
      ],
    );
  }

  Widget _buildReview(ImportedTimesheet timesheet) {
    final assignments = _activeAssignments();
    final projects = {
      for (final p in ref.watch(projectsProvider).valueOrNull ?? <Project>[])
        p.id: p,
    };
    final clients = {
      for (final c in ref.watch(workClientsProvider).valueOrNull ?? <Client>[])
        c.id: c,
    };
    final plan = _plan();
    final skipped = plan?.skippedDates.toSet() ?? const <DateTime>{};
    final monthLabel = DateFormat.yMMMM().format(
      DateTime(timesheet.year, timesheet.month),
    );
    final details = [
      ?timesheet.professionalName,
      ?timesheet.clientName,
      ?timesheet.projectName,
    ];
    final hoursByType = timesheet.hoursByType;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.description_outlined,
                      size: 18,
                      color: tsPurple,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _fileName ?? '',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: tsInk,
                        ),
                      ),
                    ),
                    Text(
                      _importer?.displayName ?? '',
                      style: const TextStyle(fontSize: 10, color: tsMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '$monthLabel · ${formatHours(timesheet.totalHours)}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: tsInk,
                  ),
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    details.join(' · '),
                    style: const TextStyle(fontSize: 12, color: tsMuted),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final type in TimeEntryType.values)
                      if (hoursByType[type] != null)
                        TypeChip(type: type, hours: hoursByType[type]),
                  ],
                ),
                if (timesheet.totalKilometers > 0) ...[
                  const SizedBox(height: 10),
                  Text(
                    '${timesheet.totalKilometers.toStringAsFixed(0)} km '
                    'in the file (kilometers are not imported).',
                    style: const TextStyle(fontSize: 11, color: tsMuted),
                  ),
                ],
              ],
            ),
          ),
          for (final warning in timesheet.warnings) ...[
            const SizedBox(height: 8),
            _Notice(
              icon: Icons.warning_amber_rounded,
              color: tsWarning,
              text: warning,
            ),
          ],
          if (_sameFileImported() case final same?) ...[
            const SizedBox(height: 8),
            _Notice(
              icon: Icons.content_copy_outlined,
              color: tsPurple,
              text:
                  'You imported this exact file on '
                  '${DateFormat.yMMMd().add_Hm().format(same.createdAt)}.',
            ),
          ],
          if (plan?.replaces case final replaced?) ...[
            const SizedBox(height: 8),
            _Notice(
              icon: Icons.swap_horiz,
              color: tsWarning,
              text: _replaceSummary(plan!, replaced),
            ),
          ],
          const SizedBox(height: 16),
          if (assignments.isEmpty)
            const _Notice(
              icon: Icons.info_outline,
              color: tsPurple,
              text:
                  'Create an active assignment under Projects & assignments '
                  'before importing.',
            )
          else
            DropdownButtonFormField<String>(
              initialValue: _assignmentId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Log hours on assignment',
              ),
              items: [
                for (final assignment in assignments)
                  DropdownMenuItem(
                    value: assignment.id,
                    child: Text(
                      _assignmentLabel(assignment, projects, clients),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _assignmentId = value),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Each day starts at',
                  style: TextStyle(fontSize: 13, color: tsInk),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _startTime,
                        );
                        if (picked != null) {
                          setState(() => _startTime = picked);
                        }
                      },
                icon: const Icon(Icons.schedule, size: 16),
                label: Text(_startTime.format(context)),
              ),
            ],
          ),
          CheckboxListTile(
            value: _skipDaysWithEntries,
            onChanged: _busy
                ? null
                : (value) => setState(() => _skipDaysWithEntries = value!),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text(
              'Skip days that already have entries',
              style: TextStyle(fontSize: 13),
            ),
            subtitle: skipped.isEmpty
                ? null
                : Text(
                    '${skipped.length} day${skipped.length == 1 ? '' : 's'} '
                    'will be skipped',
                    style: const TextStyle(fontSize: 11),
                  ),
          ),
          if (plan != null && plan.leaveDates.isNotEmpty)
            CheckboxListTile(
              value: _bookLeave,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _bookLeave = value!),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                'Also book ${plan.leaveDates.length} PTO '
                'day${plan.leaveDates.length == 1 ? '' : 's'} '
                '(${formatHours(plan.leaveHours.values.fold(0.0, (a, b) => a + b))}) '
                'as vacation in Leave & allowances',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          const SizedBox(height: 8),
          _DaysPreview(days: timesheet.days, skipped: skipped),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _Notice(icon: Icons.error_outline, color: tsDanger, text: _error!),
          ],
        ],
      ),
    );
  }

  String _replaceSummary(TimesheetImportPlan plan, TimesheetFile replaced) {
    String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
    final removed = [
      count(plan.entriesToRemove.length, 'entry', 'entries'),
      if (plan.leaveDatesToRemove.isNotEmpty)
        count(plan.leaveDatesToRemove.length, 'vacation day', 'vacation days'),
    ].join(' and ');
    final edited = plan.editedEntriesRemoved;
    final editedNote = edited > 0
        ? ', including ${count(edited, 'entry', 'entries')} you edited since'
        : '';
    return 'Replaces your import of “${replaced.fileName}” from '
        '${DateFormat.yMMMd().format(replaced.createdAt)}: removes $removed '
        'it created$editedNote. Entries you added by hand are kept. The old '
        'file stays in the archive.';
  }

  String _assignmentLabel(
    Assignment assignment,
    Map<String, Project> projects,
    Map<String, Client> clients,
  ) {
    final project = projects[assignment.projectId];
    final client = clients[project?.clientId];
    final context = [?project?.name, ?client?.name].join(' · ');
    return context.isEmpty ? assignment.name : '${assignment.name} — $context';
  }
}

class _DaysPreview extends StatelessWidget {
  const _DaysPreview({required this.days, required this.skipped});

  final List<ImportedTimesheetDay> days;
  final Set<DateTime> skipped;

  @override
  Widget build(BuildContext context) {
    final rows = days.where((day) => day.totalHours > 0).toList();
    if (rows.isEmpty) {
      return const _Notice(
        icon: Icons.info_outline,
        color: tsMuted,
        text: 'This timesheet has no hours to import.',
      );
    }
    return Container(
      constraints: const BoxConstraints(maxHeight: 260),
      decoration: BoxDecoration(
        border: Border.all(color: tsBorder),
        borderRadius: BorderRadius.circular(10),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: rows.length,
        separatorBuilder: (_, _) => const Divider(height: 1, color: tsBorder),
        itemBuilder: (context, index) {
          final day = rows[index];
          final isSkipped = skipped.contains(day.date);
          return Opacity(
            opacity: isSkipped ? 0.45 : 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  SizedBox(
                    width: 92,
                    child: Text(
                      DateFormat('EEE d MMM').format(day.date),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: tsInk,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final type in TimeEntryType.values)
                          if (day.hours[type] != null)
                            TypeChip(type: type, hours: day.hours[type]),
                        if (day.description != null)
                          Text(
                            day.description!,
                            style: const TextStyle(
                              fontSize: 11,
                              color: tsMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (isSkipped)
                    const Text(
                      'already logged',
                      style: TextStyle(fontSize: 10, color: tsMuted),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 12, color: color)),
        ),
      ],
    ),
  );
}
