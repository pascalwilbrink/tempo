import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../holidays/application/public_holiday_providers.dart';
import '../../leave/application/leave_providers.dart';
import '../../settings/application/settings_providers.dart';
import '../../time_tracking/application/time_tracking_providers.dart';
import '../../work/application/work_providers.dart';
import '../domain/app_notification.dart';

/// Current notifications, recomputed as data changes and once a minute.
final notificationsProvider = Provider.autoDispose<List<AppNotification>>((
  ref,
) {
  final now = ref.watch(minuteClockProvider).valueOrNull ?? DateTime.now();
  final entries = ref.watch(timeEntriesProvider).valueOrNull;
  // Wait for entries; everything else degrades to "nothing to report".
  if (entries == null) return const [];
  final allowance = ref.watch(leaveAllowanceProvider(now.year));
  return buildNotifications(
    now: now,
    entries: entries,
    assignments: ref.watch(assignmentsProvider).valueOrNull ?? const [],
    settings: ref.watch(settingsProvider),
    holidays: ref.watch(publicHolidayDatesProvider(now.year)),
    leaveDays: ref.watch(leaveDaysProvider(now.year)).valueOrNull ?? const [],
    allowance: allowance.valueOrNull,
    allowanceLoaded: allowance.hasValue,
  );
});
