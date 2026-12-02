import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/clients/domain/client.dart';
import 'package:tempo/features/holidays/application/public_holiday_providers.dart';
import 'package:tempo/features/settings/application/settings_providers.dart';
import 'package:tempo/features/settings/domain/user_settings.dart';
import 'package:tempo/features/time_tracking/application/time_tracking_providers.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';
import 'package:tempo/features/reports/presentation/reports_page.dart';
import 'package:tempo/features/timesheets/application/timesheet_import_providers.dart';
import 'package:tempo/features/timesheets/domain/timesheet_archive.dart';
import 'package:tempo/features/timesheets/domain/timesheet_file.dart';
import 'package:tempo/features/timesheets/presentation/timesheets_page.dart';
import 'package:tempo/features/work/application/work_providers.dart';
import 'package:tempo/features/work/domain/assignment.dart';
import 'package:tempo/features/work/domain/project.dart';

final _t = DateTime(2025);
final _today = DateTime.now();

TimeEntry _entry(
  String id,
  String assignment,
  int dayOffset, {
  String? description,
  bool running = false,
}) {
  final start = DateTime(_today.year, _today.month, 1 + dayOffset, 9);
  return TimeEntry(
    id: id,
    assignmentId: assignment,
    startedAt: running ? _today.subtract(const Duration(minutes: 5)) : start,
    endedAt: running ? null : start.add(const Duration(hours: 4)),
    description: description,
    createdAt: _t,
    updatedAt: _t,
  );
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

TimesheetFile _file(String id, TimesheetFileStatus status) => TimesheetFile(
  id: id,
  kind: TimesheetFileKind.imported,
  month: DateTime(_today.year, _today.month),
  fileName: '$id.xlsx',
  storagePath: 'x/$id.xlsx',
  size: 3,
  sha256: id,
  createdAt: _t,
  status: status,
  entryCount: 21,
);

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  List<TimeEntry>? entries,
  List<TimesheetFile> files = const [],
  TimesheetArchive? archive,
  List<String>? saved,
  bool generation = true,
}) async {
  tester.view.physicalSize = const Size(1300, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        timeEntriesProvider.overrideWith(
          (ref) => Stream.value(
            entries ??
                [
                  _entry('e1', 'a1', 0, description: 'API integration'),
                  _entry('e2', 'a2', 0, description: 'Interviews'),
                  _entry('e3', 'a1', 0, description: 'Code review'),
                ],
          ),
        ),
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
            Assignment(
              id: 'a2',
              projectId: 'p2',
              name: 'Research lab',
              isBillable: false,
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
            Project(
              id: 'p2',
              clientId: 'c2',
              name: 'Lab',
              isArchived: false,
              createdAt: _t,
              updatedAt: _t,
            ),
          ]),
        ),
        workClientsProvider.overrideWith(
          (ref) => Stream.value([
            Client(id: 'c1', name: 'Acme', createdAt: _t, updatedAt: _t),
            Client(id: 'c2', name: 'Globex', createdAt: _t, updatedAt: _t),
          ]),
        ),
        settingsStreamProvider.overrideWith(
          (ref) => Stream.value(const UserSettings()),
        ),
        publicHolidayDatesProvider.overrideWith((ref, year) => <DateTime>{}),
        timesheetFilesProvider.overrideWith(
          (ref, month) => Stream.value(files),
        ),
        if (archive != null)
          timesheetArchiveProvider.overrideWithValue(archive),
        timesheetGenerationAvailableProvider.overrideWithValue(generation),
        reportFileSaverProvider.overrideWithValue((name, bytes) async {
          saved?.add(name);
          return true;
        }),
      ],
      child: MaterialApp(home: Scaffold(body: page)),
    ),
  );
  await tester.pumpAndSettle();
}

/// Unmount so the running-timer ticker is cancelled before the test ends.
Future<void> _unmount(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

void main() {
  testWidgets('time tracking uses its own titles and offers a timer', (
    tester,
  ) async {
    await _pump(tester, const TimesheetsPage.timeTracking());

    expect(find.text('Time tracking'), findsOneWidget);
    expect(find.text('Every hour, accounted for.'), findsOneWidget);
    expect(find.text('Time entries'), findsOneWidget);
    expect(find.text('Start timer'), findsOneWidget);
    expect(
      find.textContaining('Use a saved template', findRichText: true),
      findsOneWidget,
    );
    await _unmount(tester);
  });

  testWidgets('timesheets has no timer button', (tester) async {
    await _pump(tester, const TimesheetsPage());

    expect(find.text('Monthly timesheet'), findsOneWidget);
    expect(find.text('Start timer'), findsNothing);
    await _unmount(tester);
  });

  testWidgets('search narrows the table to matching entries', (tester) async {
    await _pump(tester, const TimesheetsPage());
    expect(find.text('Showing 3 entries'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'review');
    await tester.pumpAndSettle();
    expect(find.text('Showing 1 entry'), findsOneWidget);
    expect(find.text('Code review'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'nothing like this');
    await tester.pumpAndSettle();
    expect(find.text('No entries match your search or filter'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('the client filter lists clients with entries', (tester) async {
    await _pump(tester, const TimesheetsPage());

    await tester.tap(find.text('All clients'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Globex').last);
    await tester.pumpAndSettle();

    expect(find.text('Showing 1 entry'), findsOneWidget);
    expect(find.text('Interviews'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('a running timer shows a Stop bar instead of Start timer', (
    tester,
  ) async {
    await _pump(
      tester,
      const TimesheetsPage.timeTracking(),
      entries: [
        _entry('e1', 'a1', 0),
        _entry('run', 'a2', 0, description: 'Deep work', running: true),
      ],
    );

    expect(find.text('Stop'), findsOneWidget);
    expect(find.text('Research lab'), findsWidgets);
    expect(find.text('Start timer'), findsNothing);
    await _unmount(tester);
  });

  testWidgets('lists the month\'s files and downloads them', (tester) async {
    final archive = _FakeArchive();
    final saved = <String>[];
    await _pump(
      tester,
      const TimesheetsPage(),
      files: [
        _file('current', TimesheetFileStatus.active),
        _file('earlier', TimesheetFileStatus.superseded),
      ],
      archive: archive,
      saved: saved,
    );

    expect(find.text('Timesheet files'), findsOneWidget);
    expect(find.text('Current'), findsOneWidget);
    expect(find.text('Replaced'), findsOneWidget);

    await tester.tap(find.byTooltip('Download earlier.xlsx'));
    await tester.pumpAndSettle();

    expect(archive.downloaded, ['x/earlier.xlsx']);
    expect(saved, ['earlier.xlsx']);
    await _unmount(tester);
  });

  testWidgets('hides the files panel when the month has none', (tester) async {
    await _pump(tester, const TimesheetsPage());

    expect(find.text('Timesheet files'), findsNothing);
    await _unmount(tester);
  });

  testWidgets('only the Timesheets page offers to generate a timesheet', (
    tester,
  ) async {
    await _pump(tester, const TimesheetsPage());
    expect(find.text('Generate'), findsOneWidget);
    await _unmount(tester);

    await _pump(tester, const TimesheetsPage.timeTracking());
    expect(find.text('Generate'), findsNothing);
    await _unmount(tester);
  });

  testWidgets('hides Generate where App Check is unavailable (Android)', (
    tester,
  ) async {
    await _pump(tester, const TimesheetsPage(), generation: false);
    expect(find.text('Generate'), findsNothing);
    await _unmount(tester);
  });
}
