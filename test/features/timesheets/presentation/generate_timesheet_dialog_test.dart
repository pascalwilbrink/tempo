import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/clients/domain/client.dart';
import 'package:tempo/features/reports/presentation/reports_page.dart';
import 'package:tempo/features/time_tracking/application/time_tracking_providers.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';
import 'package:tempo/features/timesheets/application/timesheet_import_providers.dart';
import 'package:tempo/features/timesheets/domain/timesheet_archive.dart';
import 'package:tempo/features/timesheets/domain/timesheet_generator.dart';
import 'package:tempo/features/timesheets/presentation/generate_timesheet_dialog.dart';
import 'package:tempo/features/work/application/work_providers.dart';
import 'package:tempo/features/work/domain/assignment.dart';
import 'package:tempo/features/work/domain/project.dart';

final _t = DateTime(2026);

class _FakeGenerator implements TimesheetGenerator {
  _FakeGenerator({this.error});

  final Object? error;
  final calls = <(DateTime, String)>[];

  @override
  Future<GeneratedTimesheet> generate({
    required DateTime month,
    required String assignmentId,
  }) async {
    calls.add((month, assignmentId));
    if (error != null) throw error!;
    return const GeneratedTimesheet(
      fileId: 'f1',
      fileName: 'Urenverantwoording 2026-08 Acme.xlsx',
      storagePath: 'users/u/timesheets/2026-08/exported/x.xlsx',
    );
  }
}

class _FakeArchive implements TimesheetArchive {
  final downloaded = <String>[];

  @override
  Future<Uint8List> download(String storagePath) async {
    downloaded.add(storagePath);
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

Assignment _assignment(String id, String name) => Assignment(
  id: id,
  projectId: 'p1',
  name: name,
  isBillable: true,
  isArchived: false,
  createdAt: _t,
  updatedAt: _t,
);

TimeEntry _entry(String assignmentId, int day, int hours) => TimeEntry(
  id: '$assignmentId-$day',
  assignmentId: assignmentId,
  startedAt: DateTime(2026, 8, day, 9),
  endedAt: DateTime(2026, 8, day, 9 + hours),
  createdAt: _t,
  updatedAt: _t,
);

Future<GenerateTimesheetResult?> Function() _open(
  WidgetTester tester, {
  required _FakeGenerator generator,
  required _FakeArchive archive,
  required List<String> saved,
}) {
  GenerateTimesheetResult? result;
  var closed = false;
  return () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          timesheetGeneratorProvider.overrideWithValue(generator),
          timesheetArchiveProvider.overrideWithValue(archive),
          reportFileSaverProvider.overrideWithValue((name, bytes) async {
            saved.add(name);
            return true;
          }),
          timeEntriesProvider.overrideWith(
            (ref) => Stream.value([
              _entry('a1', 3, 2),
              _entry('a2', 4, 8),
              _entry('a2', 5, 8),
              // Another month: ignored.
              TimeEntry(
                id: 'old',
                assignmentId: 'a1',
                startedAt: DateTime(2026, 7, 1, 9),
                endedAt: DateTime(2026, 7, 1, 23),
                createdAt: _t,
                updatedAt: _t,
              ),
            ]),
          ),
          assignmentsProvider.overrideWith(
            (ref) => Stream.value([
              _assignment('a1', 'Backend'),
              _assignment('a2', 'Frontend'),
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
                ref.watch(timeEntriesProvider);
                return TextButton(
                  onPressed: () async {
                    result = await showGenerateTimesheetDialog(
                      context,
                      month: DateTime(2026, 8),
                    );
                    closed = true;
                  },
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
    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    return closed ? result : null;
  };
}

void main() {
  testWidgets('generates for the busiest assignment, then downloads', (
    tester,
  ) async {
    final generator = _FakeGenerator();
    final archive = _FakeArchive();
    final saved = <String>[];

    final result = await _open(
      tester,
      generator: generator,
      archive: archive,
      saved: saved,
    )();

    expect(generator.calls, [(DateTime(2026, 8), 'a2')]);
    expect(archive.downloaded, ['users/u/timesheets/2026-08/exported/x.xlsx']);
    expect(saved, ['Urenverantwoording 2026-08 Acme.xlsx']);
    expect(result?.saved, isTrue);
    expect(find.byType(GenerateTimesheetDialog), findsNothing);
  });

  testWidgets('shows the error and stays open', (tester) async {
    final generator = _FakeGenerator(
      error: const TimesheetGenerationException(
        'The timesheet template is not available.',
      ),
    );
    final archive = _FakeArchive();

    final result = await _open(
      tester,
      generator: generator,
      archive: archive,
      saved: [],
    )();

    expect(result, isNull);
    expect(
      find.text(
        'Could not generate the timesheet: The timesheet template is not '
        'available.',
      ),
      findsOneWidget,
    );
    expect(archive.downloaded, isEmpty);
    expect(find.byType(GenerateTimesheetDialog), findsOneWidget);
  });
}
