import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/core/theme/app_theme.dart';
import 'package:tempo/core/theme/tempo_palette.dart';
import 'package:tempo/features/auth/data/firebase_auth_service.dart';
import 'package:tempo/features/budgets/application/budget_providers.dart';
import 'package:tempo/features/budgets/domain/budget.dart';
import 'package:tempo/features/budgets/domain/expense.dart';
import 'package:tempo/features/budgets/presentation/budgets_page.dart';
import 'package:tempo/features/clients/application/client_providers.dart';
import 'package:tempo/features/clients/presentation/clients_page.dart';
import 'package:tempo/features/clients/domain/client.dart';
import 'package:tempo/features/dashboard/presentation/dashboard_page.dart';
import 'package:tempo/features/holidays/application/public_holiday_providers.dart';
import 'package:tempo/features/leave/application/leave_providers.dart';
import 'package:tempo/features/leave/domain/leave_allowance.dart';
import 'package:tempo/features/leave/domain/leave_day.dart';
import 'package:tempo/features/leave/presentation/leave_page.dart';
import 'package:tempo/features/reports/presentation/reports_page.dart';
import 'package:tempo/features/settings/application/settings_providers.dart';
import 'package:tempo/features/settings/domain/user_settings.dart';
import 'package:tempo/features/templates/application/template_providers.dart';
import 'package:tempo/features/templates/domain/time_entry_template.dart';
import 'package:tempo/features/templates/presentation/templates_page.dart';
import 'package:tempo/features/time_tracking/application/time_tracking_providers.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';
import 'package:tempo/features/time_tracking/presentation/time_tracking_page.dart';
import 'package:tempo/features/timesheets/application/timesheet_import_providers.dart';
import 'package:tempo/features/timesheets/domain/timesheet_file.dart';
import 'package:tempo/features/timesheets/presentation/timesheets_page.dart';
import 'package:tempo/features/work/application/work_providers.dart';
import 'package:tempo/features/work/domain/assignment.dart';
import 'package:tempo/features/work/domain/project.dart';
import 'package:tempo/features/work/presentation/work_overview_page.dart';
import 'package:tempo/features/notifications/application/notification_providers.dart';

import '../helpers/fake_push_registration.dart';

final _t = DateTime(2025);
final _now = DateTime.now();

List<TimeEntry> _entries() => [
  for (var i = 1; i <= 120; i++)
    () {
      final day = DateTime(_now.year, _now.month, _now.day - i, 9);
      return TimeEntry(
        id: 'e$i',
        assignmentId: i.isEven ? 'a1' : 'a2',
        startedAt: day,
        endedAt: day.add(const Duration(hours: 8)),
        description: i % 3 == 0
            ? 'A rather long description of the work'
            : null,
        type: i % 10 == 0 ? TimeEntryType.training : TimeEntryType.worked,
        createdAt: day,
        updatedAt: day,
      );
    }(),
];

Widget _app(Widget page, {bool dark = false}) => ProviderScope(
  overrides: [
    pushRegistrationProvider.overrideWithValue(FakePushRegistration()),
    timesheetGenerationAvailableProvider.overrideWithValue(true),
    budgetsProvider.overrideWith(
      (ref) => Stream.value([
        Budget(
          id: 'rnd',
          name: 'Research and development with a long name',
          description: 'Courses, conferences, books and other learning',
          amounts: {_now.year: 500000},
          createdAt: _t,
          updatedAt: _t,
        ),
        Budget(
          id: 'wfh',
          name: 'Work from home',
          amounts: {_now.year: 50000},
          createdAt: _t,
          updatedAt: _t,
        ),
      ]),
    ),
    expensesProvider.overrideWith(
      (ref, year) => Stream.value([
        Expense(
          id: 'e1',
          budgetId: 'rnd',
          date: DateTime(year, 3, 2),
          amountCents: 123456789,
          description: 'A conference ticket with a very long description',
          createdAt: _t,
          updatedAt: _t,
        ),
        Expense(
          id: 'e2',
          budgetId: 'wfh',
          date: DateTime(year, 2, 1),
          amountCents: 4999,
          description: 'Lamp',
          receipt: const ExpenseReceipt(
            fileName: 'lamp.pdf',
            storagePath: 'x',
            contentType: 'application/pdf',
            size: 1,
          ),
          createdAt: _t,
          updatedAt: _t,
        ),
      ]),
    ),
    // A timesheet generated long ago: every entry changed since, so the
    // dashboard shows its longest status text.
    timesheetFilesProvider.overrideWith(
      (ref, month) => Stream.value([
        TimesheetFile(
          id: 'x-${month.month}',
          kind: TimesheetFileKind.exported,
          month: month,
          fileName: 'Urenverantwoording.xlsx',
          storagePath: 'x',
          size: 1,
          sha256: 'x',
          createdAt: _t,
          entryCount: 40,
          assignmentId: 'a1',
        ),
      ]),
    ),
    authStateProvider.overrideWith((ref) => Stream.value(null)),
    timeEntriesProvider.overrideWith((ref) => Stream.value(_entries())),
    assignmentsProvider.overrideWith(
      (ref) => Stream.value([
        Assignment(
          id: 'a1',
          projectId: 'p1',
          name: 'Backend developer with a long name',
          isBillable: true,
          budgetHours: 400,
          isArchived: false,
          createdAt: _t,
          updatedAt: _t,
        ),
        Assignment(
          id: 'a2',
          projectId: 'p2',
          name: 'Frontend',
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
          name: 'Portal',
          isArchived: false,
          createdAt: _t,
          updatedAt: _t,
        ),
      ]),
    ),
    workClientsProvider.overrideWith(
      (ref) => Stream.value([
        Client(id: 'c1', name: 'Acme', createdAt: _t, updatedAt: _t),
        Client(
          id: 'c2',
          name: 'Globex International',
          createdAt: _t,
          updatedAt: _t,
        ),
      ]),
    ),
    clientsProvider.overrideWith(
      (ref) => Stream.value([
        Client(
          id: 'c1',
          name: 'Acme',
          notes:
              'Product strategy & digital experiences with a long description',
          email: 'hello@acme-international-holdings.example',
          createdAt: _t,
          updatedAt: _t,
        ),
        Client(
          id: 'c2',
          name: 'Globex International',
          createdAt: _t,
          updatedAt: _t,
        ),
        Client(
          id: 'c3',
          name: 'Initech',
          isArchived: true,
          createdAt: _t,
          updatedAt: _t,
        ),
      ]),
    ),
    leaveDaysProvider.overrideWith((ref, year) => Stream.value(<LeaveDay>[])),
    leaveAllowanceProvider.overrideWith(
      (ref, year) => Stream.value(
        LeaveAllowance(year: year, vacationHours: 200, rndHours: 40),
      ),
    ),
    publicHolidayDatesProvider.overrideWith((ref, year) => <DateTime>{}),
    settingsStreamProvider.overrideWith(
      (ref) => Stream.value(const UserSettings()),
    ),
    templatesProvider.overrideWith(
      (ref) => Stream.value(const [
        TimeEntryTemplate(
          id: 't1',
          name: 'Standard working day',
          startMinute: 540,
          endMinute: 1020,
          notes: 'A balanced day',
          assignmentId: 'a1',
        ),
        TimeEntryTemplate(
          id: 't2',
          name: 'Friday',
          startMinute: 540,
          endMinute: 900,
        ),
      ]),
    ),
    weekdayDefaultsProvider.overrideWith(
      (ref) => Stream.value(const {1: 't1', 5: 't2'}),
    ),
  ],
  child: MaterialApp(
    theme: dark ? AppTheme.dark : AppTheme.light,
    home: Scaffold(body: page),
  ),
);

void main() {
  final pages = <String, Widget>{
    'dashboard': const DashboardPage(),
    'templates': const TemplatesPage(),
    'projects & assignments': const WorkOverviewPage(),
    'reports': const ReportsPage(),
    'clients': const ClientsPage(),
    'timesheets': const TimesheetsPage(),
    'time tracking': const TimeTrackingPage(),
    'leave': const LeavePage(),
    'budgets': const BudgetsPage(),
  };
  for (final size in const [Size(1280, 2400), Size(390, 4000)]) {
    for (final MapEntry(key: name, value: page) in pages.entries) {
      testWidgets('$name renders at ${size.width.toInt()}px', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(_app(page));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final MapEntry(key: name, value: page) in pages.entries) {
    testWidgets('$name renders in the dark theme', (tester) async {
      tester.view.physicalSize = const Size(1280, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      TempoPalette.isDark = true;
      addTearDown(() => TempoPalette.isDark = false);

      await tester.pumpWidget(_app(page, dark: true));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // The page background follows the theme.
      expect(
        tester
            .widgetList<Container>(find.byType(Container))
            .any((c) => c.color == const Color(0xFF121318)),
        isTrue,
      );
    });
  }

  testWidgets('the dashboard shows whether the timesheet is up to date', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(const DashboardPage()));
    await tester.pumpAndSettle();

    expect(find.textContaining('Timesheet · '), findsOneWidget);
    expect(find.text('Out of date'), findsOneWidget);
    expect(find.textContaining('Since then:'), findsOneWidget);
    expect(find.text('Generate again'), findsOneWidget);
  });

  testWidgets('the dashboard shows this year\'s budgets', (tester) async {
    tester.view.physicalSize = const Size(1280, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(const DashboardPage()));
    await tester.pumpAndSettle();

    expect(find.text('Budgets'), findsOneWidget);
    expect(find.text('${_now.year} · 1 expense ready to send'), findsOneWidget);
    // R&D is far over its €5,000; work from home has €450.01 left.
    expect(find.text('€1,229,567.89 over'), findsOneWidget);
    expect(find.text('€450.01 left'), findsOneWidget);
  });
}
