import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/data/firebase_auth_service.dart';
import '../features/leave/application/leave_providers.dart';
import '../features/settings/application/settings_providers.dart';
import '../features/settings/domain/user_settings.dart';
import '../features/settings/presentation/reminder_banner.dart';
import '../features/time_tracking/presentation/time_entry_dialog.dart';

class AppShell extends ConsumerWidget {
  const AppShell({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = GoRouterState.of(context).matchedLocation;
    final selected = location.startsWith('/time-tracking')
        ? 1
        : location.startsWith('/timesheets')
        ? 2
        : location.startsWith('/clients')
        ? 4
        : location.startsWith('/leave')
        ? 5
        : location.startsWith('/templates')
        ? 6
        : location.startsWith('/settings')
        ? 8
        : location.startsWith('/reports')
        ? 7
        : (location.startsWith('/projects') ||
              location.startsWith('/assignments'))
        ? 3
        : 0;
    Future<void> signOut() => ref.read(authServiceProvider).signOut();

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 850;
          final sidebar = _Sidebar(selectedIndex: selected);
          return Scaffold(
            drawer: compact ? Drawer(child: sidebar) : null,
            body: Row(
              children: [
                if (!compact) SizedBox(width: 248, child: sidebar),
                Expanded(
                  child: Column(
                    children: [
                      _TopBar(compact: compact, onSignOut: signOut),
                      const ReminderBanner(),
                      Expanded(child: child),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({required this.compact, required this.onSignOut});
  final bool compact;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dateFormat = ref.watch(settingsProvider).dateFormat;
    return Container(
      height: 66,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE9EAF0))),
      ),
      child: Row(
        children: [
          if (compact)
            Builder(
              builder: (context) => IconButton(
                onPressed: () => Scaffold.of(context).openDrawer(),
                icon: const Icon(Icons.menu),
              ),
            ),
          Expanded(
            child: Text(
              dateFormat == DateDisplayFormat.medium
                  ? MaterialLocalizations.of(
                      context,
                    ).formatFullDate(DateTime.now())
                  : dateFormat.format(DateTime.now()),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF777D8E), fontSize: 13),
            ),
          ),
          const Icon(Icons.notifications_none, color: Color(0xFF777D8E)),
          const SizedBox(width: 18),
          const CircleAvatar(
            radius: 16,
            backgroundColor: Color(0xFFE9EAFE),
            child: Text(
              'PW',
              style: TextStyle(fontSize: 10, color: Color(0xFF5548DE)),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Sign out',
            onPressed: onSignOut,
            icon: const Icon(Icons.logout, size: 19),
          ),
          const SizedBox(width: 8),
          compact
              ? IconButton.filled(
                  tooltip: 'Add time',
                  onPressed: () => showTimeEntryDialog(context, ref),
                  icon: const Icon(Icons.add, size: 20),
                )
              : FilledButton.icon(
                  onPressed: () => showTimeEntryDialog(context, ref),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add time'),
                ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.selectedIndex});
  final int selectedIndex;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 22, 16, 44),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xFF5A4BE5),
                    borderRadius: BorderRadius.all(Radius.circular(10)),
                  ),
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: Icon(Icons.schedule, color: Colors.white),
                  ),
                ),
                SizedBox(width: 10),
                Text(
                  'tempo',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                  ),
                ),
                SizedBox(width: 10),
                Text(
                  'PERSONAL',
                  style: TextStyle(
                    fontSize: 9,
                    color: Color(0xFF9A9EAC),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const _SectionLabel('WORKSPACE'),
          _NavItem(
            icon: Icons.grid_view_rounded,
            label: 'Dashboard',
            selected: selectedIndex == 0,
            onTap: () => context.go('/'),
          ),
          _NavItem(
            icon: Icons.schedule_outlined,
            label: 'Time tracking',
            selected: selectedIndex == 1,
            onTap: () => context.go('/time-tracking'),
          ),
          _NavItem(
            icon: Icons.receipt_long_outlined,
            label: 'Timesheets',
            selected: selectedIndex == 2,
            onTap: () => context.go('/timesheets'),
          ),
          _NavItem(
            icon: Icons.work_outline,
            label: 'Projects & assignments',
            selected: selectedIndex == 3,
            onTap: () => context.go('/projects'),
          ),
          _NavItem(
            icon: Icons.people_outline,
            label: 'Clients',
            selected: selectedIndex == 4,
            onTap: () => context.go('/clients'),
          ),
          const SizedBox(height: 24),
          const _SectionLabel('INSIGHTS'),
          _NavItem(
            icon: Icons.calendar_month_outlined,
            label: 'Leave & allowances',
            selected: selectedIndex == 5,
            onTap: () => context.go('/leave'),
          ),
          _NavItem(
            icon: Icons.bolt_outlined,
            label: 'Templates',
            selected: selectedIndex == 6,
            onTap: () => context.go('/templates'),
          ),
          _NavItem(
            icon: Icons.show_chart,
            label: 'Reports & analytics',
            selected: selectedIndex == 7,
            onTap: () => context.go('/reports'),
          ),
          const SizedBox(height: 24),
          const _SectionLabel('PREFERENCES'),
          _NavItem(
            icon: Icons.tune,
            label: 'Settings',
            selected: selectedIndex == 8,
            onTap: () => context.go('/settings'),
          ),
          const Spacer(),
          const _VacationBalanceCard(),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, 18),
            child: Row(
              children: [
                Icon(Icons.help_outline, size: 18, color: Color(0xFF85899A)),
                SizedBox(width: 10),
                Text(
                  'Help & feedback',
                  style: TextStyle(fontSize: 12, color: Color(0xFF777D8E)),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE9EAF0)),
          const Padding(
            padding: EdgeInsets.all(18),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: Color(0xFFE9EAFE),
                  child: Text(
                    'PW',
                    style: TextStyle(fontSize: 10, color: Color(0xFF5548DE)),
                  ),
                ),
                SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Personal account',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Tempo workspace',
                      style: TextStyle(fontSize: 10, color: Color(0xFF9296A4)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VacationBalanceCard extends ConsumerWidget {
  const _VacationBalanceCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance = ref.watch(currentVacationBalanceProvider);
    String days(double value) => value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString();
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Material(
        color: const Color(0xFFFAF9FF),
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: Color(0xFFE9E7F5)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => context.go('/leave'),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Vacation balance',
                      style: TextStyle(fontSize: 11, color: Color(0xFF85899A)),
                    ),
                    const Spacer(),
                    Text(
                      balance == null
                          ? '— days'
                          : '${days(balance.remaining)} days',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF5A4BE5),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: balance?.bookedFraction ?? 0,
                  minHeight: 5,
                  backgroundColor: const Color(0xFFEAEAF2),
                  color: const Color(0xFF6254E8),
                ),
                const SizedBox(height: 8),
                Text(
                  balance == null
                      ? 'Set up your leave allowance'
                      : '${balance.booked} of ${days(balance.allowance)} '
                            'days booked this year',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF9A9EAC),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 0, 12, 10),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 9,
        letterSpacing: 1.2,
        fontWeight: FontWeight.w700,
        color: Color(0xFFA0A4B1),
      ),
    ),
  );
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    this.selected = false,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
    child: Material(
      color: selected ? const Color(0xFFF0EEFF) : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: SizedBox(
          height: 42,
          child: Row(
            children: [
              const SizedBox(width: 12),
              Icon(
                icon,
                size: 19,
                color: selected
                    ? const Color(0xFF594CE4)
                    : const Color(0xFF9297A7),
              ),
              const SizedBox(width: 12),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? const Color(0xFF594CE4)
                      : const Color(0xFF74798A),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
