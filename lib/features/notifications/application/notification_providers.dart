import 'package:firebase_app_installations/firebase_app_installations.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/firebase_auth_service.dart';
import '../../budgets/application/budget_providers.dart';
import '../../clients/application/client_providers.dart';
import '../../holidays/application/public_holiday_providers.dart';
import '../../leave/application/leave_providers.dart';
import '../../settings/application/settings_providers.dart';
import '../../time_tracking/application/time_tracking_providers.dart';
import '../../timesheets/application/timesheet_import_providers.dart';
import '../../timesheets/domain/timesheet_file.dart';
import '../../work/application/work_providers.dart';
import '../data/firebase_push_registration.dart';
import '../domain/app_notification.dart';
import '../domain/push_registration.dart';

/// Current notifications, recomputed as data changes and once a minute.
final notificationsProvider = Provider.autoDispose<List<AppNotification>>((
  ref,
) {
  final now = ref.watch(minuteClockProvider).valueOrNull ?? DateTime.now();
  final entries = ref.watch(timeEntriesProvider).valueOrNull;
  // Wait for entries; everything else degrades to "nothing to report".
  if (entries == null) return const [];
  final allowance = ref.watch(leaveAllowanceProvider(now.year));
  final previousFiles = ref
      .watch(timesheetFilesProvider(DateTime(now.year, now.month - 1)))
      .valueOrNull;
  return buildNotifications(
    now: now,
    entries: entries,
    assignments: ref.watch(assignmentsProvider).valueOrNull ?? const [],
    settings: ref.watch(settingsProvider),
    holidays: ref.watch(publicHolidayDatesProvider(now.year)),
    leaveDays: ref.watch(leaveDaysProvider(now.year)).valueOrNull ?? const [],
    allowance: allowance.valueOrNull,
    allowanceLoaded: allowance.hasValue,
    previousTimesheetGenerated: previousFiles?.any(
      (file) => file.kind == TimesheetFileKind.exported,
    ),
    // Last year's too, so December's expenses are still flagged in January.
    expenses: [
      ...?ref.watch(expensesProvider(now.year)).valueOrNull,
      ...?ref.watch(expensesProvider(now.year - 1)).valueOrNull,
    ],
    expenseEmailSet: ref.watch(settingsProvider).expenseEmail != null,
  );
});

/// This device's push registration (end-of-day reminders).
final pushRegistrationProvider = Provider<PushRegistration>(
  (ref) => FirebasePushRegistration(
    messaging: FirebaseMessaging.instance,
    installations: FirebaseInstallations.instance,
    firestore: ref.watch(firebaseFirestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
  ),
);

/// Push status of this device; invalidate after enabling or disabling.
final pushStatusProvider = FutureProvider.autoDispose<PushStatus>(
  (ref) => ref.watch(pushRegistrationProvider).status(),
);
