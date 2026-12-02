import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../holidays/application/public_holiday_providers.dart';
import '../../time_tracking/application/time_tracking_providers.dart';
import '../application/settings_providers.dart';
import '../../../core/theme/tempo_palette.dart';

/// Date (midnight) on which the reminder was dismissed this session.
final _dismissedOnProvider = StateProvider<DateTime?>((ref) => null);

/// In-app daily reminder, shown under the top bar when it's past the
/// reminder time and nothing has been logged today.
class ReminderBanner extends ConsumerWidget {
  const ReminderBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    if (!settings.reminderEnabled) return const SizedBox.shrink();
    final now = ref.watch(minuteClockProvider).valueOrNull ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (ref.watch(_dismissedOnProvider) == today) {
      return const SizedBox.shrink();
    }
    final entries = ref.watch(timeEntriesProvider).valueOrNull;
    if (entries == null) return const SizedBox.shrink();
    final loggedToday = entries.any(
      (entry) =>
          entry.startedAt.year == now.year &&
          entry.startedAt.month == now.month &&
          entry.startedAt.day == now.day,
    );
    final isHoliday = ref
        .watch(publicHolidayDatesProvider(today.year))
        .contains(today);
    if (!settings.shouldRemind(
      now: now,
      loggedToday: loggedToday,
      isHoliday: isHoliday,
    )) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      decoration: BoxDecoration(
        color: themed(const Color(0xFFF1F0FF)),
        border: Border(
          bottom: BorderSide(color: themed(const Color(0xFFE4E1FB))),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.notifications_active_outlined,
            size: 18,
            color: themed(const Color(0xFF5A4BE5)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'You haven’t logged any time today.',
              style: TextStyle(
                fontSize: 12,
                color: themed(const Color(0xFF292D3D)),
              ),
            ),
          ),
          TextButton(
            onPressed: () => context.go('/time-tracking'),
            child: const Text('Log time'),
          ),
          IconButton(
            tooltip: 'Dismiss for today',
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                ref.read(_dismissedOnProvider.notifier).state = today,
            icon: Icon(
              Icons.close,
              size: 16,
              color: themed(const Color(0xFF858A9A)),
            ),
          ),
        ],
      ),
    );
  }
}
