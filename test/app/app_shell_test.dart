import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:tempo/app/app_shell.dart';
import 'package:tempo/features/auth/data/firebase_auth_service.dart';
import 'package:tempo/features/holidays/application/public_holiday_providers.dart';
import 'package:tempo/features/leave/application/leave_providers.dart';
import 'package:tempo/features/notifications/application/notification_providers.dart';
import 'package:tempo/features/notifications/domain/app_notification.dart';
import 'package:tempo/features/settings/application/settings_providers.dart';
import 'package:tempo/features/settings/domain/user_settings.dart';
import 'package:tempo/features/time_tracking/application/time_tracking_providers.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';

import '../helpers/fake_push_registration.dart';

GoRouter _router() => GoRouter(
  routes: [
    ShellRoute(
      builder: (context, state, child) => AppShell(child: child),
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('home page')),
        GoRoute(
          path: '/timesheets',
          builder: (_, state) => Text(
            'timesheets ${state.uri.queryParameters['month'] ?? 'current'}',
          ),
        ),
        GoRoute(path: '/leave', builder: (_, _) => const Text('leave page')),
      ],
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(1300, 900),
  List<AppNotification> notifications = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        pushRegistrationProvider.overrideWithValue(FakePushRegistration()),
        authStateProvider.overrideWith((ref) => Stream.value(null)),
        notificationsProvider.overrideWithValue(notifications),
        timeEntriesProvider.overrideWith(
          (ref) => Stream.value(const <TimeEntry>[]),
        ),
        settingsStreamProvider.overrideWith(
          (ref) => Stream.value(const UserSettings()),
        ),
        currentVacationBalanceProvider.overrideWithValue(null),
        publicHolidayDatesProvider.overrideWith((ref, year) => <DateTime>{}),
      ],
      child: MaterialApp.router(routerConfig: _router()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renders on desktop and phone', (tester) async {
    await _pump(tester);
    expect(find.text('home page'), findsOneWidget);
    expect(find.text('Personal account'), findsWidgets);
    expect(find.text('Add time'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _pump(tester, size: const Size(390, 800));
    expect(find.byTooltip('Open navigation'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the bell lists notifications and opens their page', (
    tester,
  ) async {
    await _pump(
      tester,
      notifications: const [
        AppNotification(
          id: 'allowance',
          title: 'Set up your leave allowance',
          detail: 'So Tempo can track your vacation balance.',
          route: '/leave',
          level: NotificationLevel.info,
        ),
      ],
    );
    expect(find.text('1'), findsOneWidget);

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    // The sidebar's vacation card shows the same text; the menu is on top.
    await tester.tap(find.text('Set up your leave allowance').last);
    await tester.pumpAndSettle();

    expect(find.text('leave page'), findsOneWidget);
  });

  testWidgets('says when there is nothing to report', (tester) async {
    await _pump(tester);

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();

    expect(find.text('You’re all caught up.'), findsOneWidget);
  });

  testWidgets('the month picker opens that month in Timesheets', (
    tester,
  ) async {
    await _pump(tester);
    final now = DateTime.now();
    final previous = DateTime(now.year, now.month - 1);

    await tester.tap(find.byTooltip('Open a month in Timesheets'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(DateFormat.yMMMM().format(previous)).last);
    await tester.pumpAndSettle();

    expect(
      find.text('timesheets ${DateFormat('yyyy-MM').format(previous)}'),
      findsOneWidget,
    );
  });

  testWidgets('the menu button collapses the sidebar on desktop', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('Reports & analytics'), findsOneWidget);

    await tester.tap(find.byTooltip('Toggle sidebar'));
    await tester.pumpAndSettle();
    expect(find.text('Reports & analytics'), findsNothing);

    await tester.tap(find.byTooltip('Toggle sidebar'));
    await tester.pumpAndSettle();
    expect(find.text('Reports & analytics'), findsOneWidget);
  });
}
