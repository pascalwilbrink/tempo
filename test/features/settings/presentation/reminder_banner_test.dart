import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/settings/application/settings_providers.dart';
import 'package:tempo/features/settings/domain/user_settings.dart';
import 'package:tempo/features/settings/presentation/reminder_banner.dart';
import 'package:tempo/features/time_tracking/application/time_tracking_providers.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';

// Wednesday, after the reminder time.
final _now = DateTime(2026, 12, 2, 17, 30);

Widget _app({
  required UserSettings settings,
  List<TimeEntry> entries = const [],
}) => ProviderScope(
  overrides: [
    settingsStreamProvider.overrideWith((ref) => Stream.value(settings)),
    minuteClockProvider.overrideWith((ref) => Stream.value(_now)),
    timeEntriesProvider.overrideWith((ref) => Stream.value(entries)),
  ],
  child: const MaterialApp(home: Scaffold(body: ReminderBanner())),
);

const _enabled = UserSettings(reminderEnabled: true, reminderMinute: 17 * 60);

void main() {
  testWidgets('shows when nothing is logged after the reminder time', (
    tester,
  ) async {
    await tester.pumpWidget(_app(settings: _enabled));
    await tester.pumpAndSettle();

    expect(find.text('You haven’t logged any time today.'), findsOneWidget);
  });

  testWidgets('can be dismissed for the day', (tester) async {
    await tester.pumpWidget(_app(settings: _enabled));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Dismiss for today'));
    await tester.pumpAndSettle();

    expect(find.text('You haven’t logged any time today.'), findsNothing);
  });

  testWidgets('stays hidden once time is logged today', (tester) async {
    await tester.pumpWidget(
      _app(
        settings: _enabled,
        entries: [
          TimeEntry(
            id: 'e1',
            assignmentId: 'a1',
            startedAt: DateTime(2026, 12, 2, 9),
            endedAt: DateTime(2026, 12, 2, 10),
            createdAt: _now,
            updatedAt: _now,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('stays hidden when reminders are off', (tester) async {
    await tester.pumpWidget(_app(settings: const UserSettings()));
    await tester.pumpAndSettle();

    expect(find.byType(TextButton), findsNothing);
  });
}
