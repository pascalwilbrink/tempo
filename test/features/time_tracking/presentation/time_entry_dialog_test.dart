import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/clients/domain/client.dart';
import 'package:tempo/features/templates/application/template_providers.dart';
import 'package:tempo/features/templates/domain/time_entry_template.dart';
import 'package:tempo/features/time_tracking/application/time_tracking_providers.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';
import 'package:tempo/features/time_tracking/domain/time_entry_repository.dart';
import 'package:tempo/features/time_tracking/presentation/time_entry_dialog.dart';
import 'package:tempo/features/work/application/work_providers.dart';
import 'package:tempo/features/work/domain/assignment.dart';
import 'package:tempo/features/work/domain/project.dart';

final _t = DateTime(2026);

class _FakeRepository implements TimeEntryRepository {
  final created = <TimeEntry>[];
  final updated = <TimeEntry>[];

  @override
  Future<TimeEntry> createTimeEntry({
    required String assignmentId,
    required DateTime startedAt,
    required DateTime endedAt,
    String? description,
    TimeEntryType type = TimeEntryType.worked,
  }) async {
    final entry = TimeEntry(
      id: 'new',
      assignmentId: assignmentId,
      startedAt: startedAt,
      endedAt: endedAt,
      description: description,
      type: type,
      createdAt: startedAt,
      updatedAt: startedAt,
    );
    created.add(entry);
    return entry;
  }

  @override
  Future<void> updateTimeEntry(TimeEntry entry) async => updated.add(entry);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// An existing entry today, 08:00–12:00, so new entries start at 12:00.
TimeEntry _morning(DateTime today) => TimeEntry(
  id: 'morning',
  assignmentId: 'a1',
  startedAt: DateTime(today.year, today.month, today.day, 8),
  endedAt: DateTime(today.year, today.month, today.day, 12),
  description: 'Standup and review',
  createdAt: _t,
  updatedAt: _t,
);

Future<_FakeRepository> _pump(
  WidgetTester tester, {
  TimeEntry? edit,
  List<TimeEntryTemplate> templates = const [],
  Size size = const Size(1000, 1400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repository = _FakeRepository();
  final today = DateTime.now();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        timeEntryRepositoryProvider.overrideWithValue(repository),
        timeEntriesProvider.overrideWith(
          (ref) => Stream.value([_morning(today)]),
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
              projectId: 'p1',
              name: 'Research',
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
          ]),
        ),
        workClientsProvider.overrideWith(
          (ref) => Stream.value([
            Client(id: 'c1', name: 'Acme', createdAt: _t, updatedAt: _t),
          ]),
        ),
        templatesProvider.overrideWith((ref) => Stream.value(templates)),
        weekdayDefaultsProvider.overrideWith(
          (ref) => Stream.value(const <int, String>{}),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              // Load the providers the dialog reads with ref.read.
              ref.watch(assignmentsProvider);
              ref.watch(timeEntriesProvider);
              ref.watch(templatesProvider);
              ref.watch(weekdayDefaultsProvider);
              return TextButton(
                onPressed: () => showTimeEntryDialog(context, ref, entry: edit),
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
  return repository;
}

Finder get _hoursField => find.byType(TextField).first;

void main() {
  testWidgets('logs hours after the last entry of the day', (tester) async {
    final repository = await _pump(tester);
    final today = DateTime.now();

    expect(find.text('Log your hours'), findsOneWidget);
    expect(find.text('Client: Acme · Project: Gateway'), findsOneWidget);
    await tester.enterText(_hoursField, '7,5');
    await tester.enterText(find.byType(TextField).last, 'API work');
    await tester.tap(find.text('Save entry'));
    await tester.pumpAndSettle();

    final entry = repository.created.single;
    expect(entry.assignmentId, 'a1');
    expect(entry.startedAt, DateTime(today.year, today.month, today.day, 12));
    expect(entry.duration, const Duration(hours: 7, minutes: 30));
    expect(entry.description, 'API work');
    expect(entry.type, TimeEntryType.worked);
    expect(find.text('Time logged.'), findsOneWidget);
  });

  testWidgets('edits an entry, keeping its start time', (tester) async {
    final today = DateTime.now();
    final repository = await _pump(tester, edit: _morning(today));

    expect(find.text('Edit time entry'), findsOneWidget);
    expect(find.text('Standup and review'), findsOneWidget);
    await tester.enterText(_hoursField, '4:30');
    await tester.tap(find.text('Save entry'));
    await tester.pumpAndSettle();

    final entry = repository.updated.single;
    expect(entry.id, 'morning');
    expect(entry.startedAt, DateTime(today.year, today.month, today.day, 8));
    expect(entry.endedAt, DateTime(today.year, today.month, today.day, 12, 30));
    expect(repository.created, isEmpty);
  });

  testWidgets('fills the form from a template', (tester) async {
    final repository = await _pump(
      tester,
      templates: const [
        TimeEntryTemplate(
          id: 't1',
          name: 'Course',
          startMinute: 13 * 60,
          endMinute: 16 * 60,
          notes: 'Flutter course',
          type: TimeEntryType.training,
          assignmentId: 'a2',
        ),
      ],
    );
    final today = DateTime.now();

    await tester.tap(find.text('Use template'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Course ·'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save entry'));
    await tester.pumpAndSettle();

    final entry = repository.created.single;
    expect(entry.assignmentId, 'a2');
    expect(entry.type, TimeEntryType.training);
    expect(entry.description, 'Flutter course');
    expect(entry.startedAt, DateTime(today.year, today.month, today.day, 13));
    expect(entry.duration, const Duration(hours: 3));
  });

  testWidgets('refuses entries that run past midnight', (tester) async {
    final repository = await _pump(tester);

    await tester.enterText(_hoursField, '13');
    await tester.tap(find.text('Save entry'));
    await tester.pumpAndSettle();

    expect(find.textContaining('runs past midnight'), findsOneWidget);
    expect(repository.created, isEmpty);
  });

  testWidgets('fits on a phone screen', (tester) async {
    await _pump(
      tester,
      size: const Size(360, 780),
      templates: const [
        TimeEntryTemplate(
          id: 't1',
          name: 'Day',
          startMinute: 540,
          endMinute: 1020,
        ),
      ],
    );

    expect(find.text('Save entry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
