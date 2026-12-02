import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/auth/data/firebase_auth_service.dart';
import 'package:tempo/features/holidays/application/public_holiday_providers.dart';
import 'package:tempo/features/leave/application/leave_providers.dart';
import 'package:tempo/features/notifications/application/notification_providers.dart';
import 'package:tempo/features/notifications/domain/push_registration.dart';
import 'package:tempo/features/settings/application/settings_providers.dart';
import 'package:tempo/features/settings/domain/user_settings.dart';
import 'package:tempo/features/settings/presentation/settings_page.dart';

import '../../../helpers/fake_push_registration.dart';

Future<void> _openReminders(
  WidgetTester tester,
  FakePushRegistration push,
) async {
  tester.view.physicalSize = const Size(1280, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        pushRegistrationProvider.overrideWithValue(push),
        authStateProvider.overrideWith((ref) => Stream.value(null)),
        settingsStreamProvider.overrideWith(
          (ref) => Stream.value(const UserSettings(reminderEnabled: true)),
        ),
        leaveAllowanceProvider.overrideWith((ref, year) => Stream.value(null)),
        publicHolidayDatesProvider.overrideWith((ref, year) => <DateTime>{}),
      ],
      child: const MaterialApp(home: Scaffold(body: SettingsPage())),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Reminders').first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('turns push notifications on for this device', (tester) async {
    final push = FakePushRegistration();
    await _openReminders(tester, push);

    expect(find.text('Push notifications'), findsOneWidget);
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();

    expect(push.enables, 1);
    expect(find.text('On for this device'), findsOneWidget);
    expect(find.text('Turn off'), findsOneWidget);
  });

  testWidgets('explains when notifications are blocked', (tester) async {
    await _openReminders(
      tester,
      FakePushRegistration(current: PushStatus.denied),
    );

    expect(find.textContaining('Blocked: allow notifications'), findsOneWidget);
    expect(find.text('Turn on'), findsNothing);
  });
}
