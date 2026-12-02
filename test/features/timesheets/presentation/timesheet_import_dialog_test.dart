import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/clients/domain/client.dart';
import 'package:tempo/features/leave/application/leave_providers.dart';
import 'package:tempo/features/leave/domain/leave_day.dart';
import 'package:tempo/features/time_tracking/application/time_tracking_providers.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';
import 'package:tempo/features/timesheets/application/timesheet_import_providers.dart';
import 'package:tempo/features/timesheets/domain/timesheet_archive.dart';
import 'package:tempo/features/timesheets/domain/timesheet_file.dart';
import 'package:tempo/features/timesheets/presentation/timesheet_import_dialog.dart';
import 'package:tempo/features/work/application/work_providers.dart';
import 'package:tempo/features/work/domain/assignment.dart';
import 'package:tempo/features/work/domain/project.dart';

final _t = DateTime(2026);

/// The anonymised OpenValue export for August 2026 (client Acme, project
/// Gateway, 21 days).
final _fixture = File(
  'test/fixtures/timesheets/openvalue_2026_08.xlsx',
).readAsBytesSync();

class _FakeArchive implements TimesheetArchive {
  final uploads = <String>[];
  final commits = <ImportCommit>[];

  @override
  Future<String> uploadImport({
    required DateTime month,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final path = 'users/u/timesheets/${monthKey(month)}/imported/$fileName';
    uploads.add(path);
    return path;
  }

  @override
  Future<String> commitImport(ImportCommit commit) async {
    commits.add(commit);
    return 'new-import';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

final _previousImport = TimesheetFile(
  id: 'old-import',
  kind: TimesheetFileKind.imported,
  month: DateTime(2026, 8),
  fileName: 'old.xlsx',
  storagePath: 'users/u/timesheets/2026-08/imported/old.xlsx',
  size: 100,
  sha256: 'something-else',
  createdAt: DateTime(2026, 9, 1),
  entryCount: 1,
);

DateTime _aug(int day, [int hour = 0]) => DateTime(2026, 8, day, hour);

TimeEntry _entry(String id, int day, {String? importId, bool edited = false}) =>
    TimeEntry(
      id: id,
      assignmentId: 'a1',
      startedAt: _aug(day, 9),
      endedAt: _aug(day, 17),
      createdAt: _t,
      updatedAt: edited ? _t.add(const Duration(days: 1)) : _t,
      importId: importId,
    );

Future<_FakeArchive> _openAndReview(
  WidgetTester tester, {
  List<TimesheetFile> files = const [],
  List<TimeEntry> entries = const [],
  List<LeaveDay> leave = const [],
}) async {
  tester.view.physicalSize = const Size(1200, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final archive = _FakeArchive();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        timesheetArchiveProvider.overrideWithValue(archive),
        timesheetFilesProvider.overrideWith(
          (ref, month) => Stream.value(files),
        ),
        timesheetFilePickerProvider.overrideWithValue(
          (_) async =>
              PickedTimesheetFile(name: 'august.xlsx', bytes: _fixture),
        ),
        timeEntriesProvider.overrideWith((ref) => Stream.value(entries)),
        leaveDaysProvider.overrideWith((ref, year) => Stream.value(leave)),
        assignmentsProvider.overrideWith(
          (ref) => Stream.value([
            Assignment(
              id: 'a1',
              projectId: 'p1',
              name: 'Backend',
              isBillable: true,
              isArchived: false,
              createdAt: _t,
              updatedAt: _t,
            ),
          ]),
        ),
        projectsProvider.overrideWith(
          (ref) => Stream.value([
            Project(
              id: 'p1',
              clientId: 'c1',
              name: 'Gateway',
              isArchived: false,
              createdAt: _t,
              updatedAt: _t,
            ),
          ]),
        ),
        workClientsProvider.overrideWith(
          (ref) => Stream.value([
            Client(id: 'c1', name: 'Acme', createdAt: _t, updatedAt: _t),
          ]),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              // Load the lists the dialog reads with ref.read.
              ref.watch(assignmentsProvider);
              ref.watch(projectsProvider);
              ref.watch(workClientsProvider);
              ref.watch(timeEntriesProvider);
              return TextButton(
                onPressed: () => showDialog<TimesheetImportResult>(
                  context: context,
                  builder: (_) => const TimesheetImportDialog(),
                ),
                child: const Text('open'),
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Choose a timesheet file'));
  await tester.pumpAndSettle();
  return archive;
}

Future<void> _confirmImport(WidgetTester tester) async {
  await tester.tap(find.textContaining(RegExp(r'^Import \d+ entr')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a first import uploads the file and commits its entries', (
    tester,
  ) async {
    final archive = await _openAndReview(tester);

    expect(find.textContaining('Replaces your import'), findsNothing);
    await _confirmImport(tester);

    expect(archive.uploads, [
      'users/u/timesheets/2026-08/imported/august.xlsx',
    ]);
    final commit = archive.commits.single;
    expect(commit.replaces, isNull);
    expect(commit.entryIdsToDelete, isEmpty);
    expect(commit.entries, hasLength(21));
    expect(commit.leaveDates, [_aug(3), _aug(4)]);
    expect(commit.importerId, 'openvalue');
    expect(commit.sha256, fileSha256(_fixture));
    expect(commit.storagePath, archive.uploads.single);
  });

  testWidgets('re-importing replaces the previous import, keeping manual '
      'entries', (tester) async {
    final archive = await _openAndReview(
      tester,
      files: [_previousImport],
      entries: [
        _entry('imp-3', 3, importId: 'old-import'),
        _entry('imp-6', 6, importId: 'old-import', edited: true),
        _entry('manual-5', 5),
      ],
      leave: [
        LeaveDay(
          id: '',
          date: _aug(3),
          type: LeaveType.vacation,
          hours: 8,
          createdAt: _t,
          updatedAt: _t,
          importId: 'old-import',
        ),
      ],
    );

    expect(
      find.textContaining(
        'removes 2 entries and 1 vacation day it created, including '
        '1 entry you edited since',
      ),
      findsOneWidget,
    );
    await _confirmImport(tester);

    final commit = archive.commits.single;
    expect(commit.replaces?.id, 'old-import');
    expect(commit.entryIdsToDelete, ['imp-3', 'imp-6']);
    expect(commit.leaveDatesToDelete, [_aug(3)]);
    // Aug 5 has a manual entry, so it is skipped; all other days import.
    expect(commit.entries, hasLength(20));
    expect(commit.entries.any((e) => e.startedAt.day == 5), isFalse);
    // Aug 3 was booked by the old import, so it is booked again.
    expect(commit.leaveDates, [_aug(3), _aug(4)]);
  });

  testWidgets('says when the exact same file was imported before', (
    tester,
  ) async {
    await _openAndReview(
      tester,
      files: [
        TimesheetFile(
          id: 'same',
          kind: TimesheetFileKind.imported,
          month: DateTime(2026, 8),
          fileName: 'august.xlsx',
          storagePath: 'x',
          size: _fixture.length,
          sha256: fileSha256(_fixture),
          createdAt: DateTime(2026, 9, 1, 14, 5),
        ),
      ],
    );

    expect(
      find.textContaining('You imported this exact file on'),
      findsOneWidget,
    );
  });
}
