import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../features/auth/data/firebase_auth_service.dart';
import '../features/clients/domain/client_stats.dart';
import '../features/leave/application/leave_providers.dart';
import '../features/notifications/presentation/push_listener.dart';
import '../features/notifications/application/notification_providers.dart';
import '../features/notifications/domain/app_notification.dart';
import '../features/settings/application/settings_providers.dart';
import '../features/settings/domain/user_settings.dart';
import '../features/settings/presentation/reminder_banner.dart';
import '../features/time_tracking/presentation/time_entry_dialog.dart';
import '../features/time_tracking/presentation/timer_controls.dart';

const _ink = Color(0xFF292D3D);
const _muted = Color(0xFF777D8E);
const _subtle = Color(0xFF9A9EAC);
const _purple = Color(0xFF5A4BE5);
const _border = Color(0xFFE9EAF0);
const _warning = Color(0xFFC8742A);

/// Whether the desktop sidebar is collapsed (top-bar menu button).
final sidebarCollapsedProvider = StateProvider<bool>((ref) => false);

/// Name, email and photo of the signed-in user, with fallbacks.
class _Identity {
  _Identity(User? user)
    : name = (user?.displayName?.trim().isNotEmpty ?? false)
          ? user!.displayName!.trim()
          : null,
      email = user?.email,
      photoUrl = user?.photoURL;

  final String? name;
  final String? email;
  final String? photoUrl;

  String get displayName => name ?? email ?? 'Personal account';

  String get firstName => displayName.split(RegExp(r'[\s@]')).first;

  String get initials => clientInitials(name ?? email ?? '?');
}

final _identityProvider = Provider.autoDispose<_Identity>(
  (ref) => _Identity(ref.watch(authStateProvider).valueOrNull),
);

class _UserAvatar extends ConsumerWidget {
  const _UserAvatar();

  static const radius = 16.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identity = ref.watch(_identityProvider);
    final photo = identity.photoUrl;
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFFE9EAFE),
      foregroundImage: photo == null ? null : NetworkImage(photo),
      child: identity.name == null && identity.email == null
          ? const Icon(Icons.person, size: 18, color: Color(0xFF5548DE))
          : Text(
              identity.initials,
              style: TextStyle(
                fontSize: radius * 0.62,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF5548DE),
              ),
            ),
    );
  }
}

Future<void> _showHelp(BuildContext context) async {
  showAboutDialog(
    context: context,
    applicationName: 'Tempo',
    applicationVersion: '0.1.0',
    applicationIcon: const _Logo(size: 36),
    children: const [
      Text('Personal time tracking: hours, leave, timesheets and reports.'),
      SizedBox(height: 16),
      Text(
        'Found a problem or have an idea? Open an issue at:',
        style: TextStyle(fontSize: 12),
      ),
      SizedBox(height: 4),
      SelectableText(
        'github.com/pascalwilbrink/tempo/issues',
        style: TextStyle(fontSize: 12, color: _purple),
      ),
    ],
  );
}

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
        : location.startsWith('/budgets')
        ? 9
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
    final collapsed = ref.watch(sidebarCollapsedProvider);

    return PushListener(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 850;
            final sidebar = _Sidebar(selectedIndex: selected);
            return Scaffold(
              drawer: compact ? Drawer(child: sidebar) : null,
              body: Row(
                children: [
                  if (!compact && !collapsed)
                    Container(
                      width: 248,
                      decoration: const BoxDecoration(
                        border: Border(right: BorderSide(color: _border)),
                      ),
                      child: sidebar,
                    ),
                  Expanded(
                    child: Column(
                      children: [
                        _TopBar(compact: compact),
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
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dateFormat = ref.watch(settingsProvider).dateFormat;
    final now = DateTime.now();
    return Container(
      height: 66,
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          Builder(
            builder: (context) => IconButton(
              tooltip: compact ? 'Open navigation' : 'Toggle sidebar',
              onPressed: compact
                  ? () => Scaffold.of(context).openDrawer()
                  : () => ref
                        .read(sidebarCollapsedProvider.notifier)
                        .update((value) => !value),
              icon: const Icon(Icons.menu, color: _muted),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              dateFormat == DateDisplayFormat.medium
                  ? MaterialLocalizations.of(context).formatFullDate(now)
                  : dateFormat.format(now),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _muted, fontSize: 13),
            ),
          ),
          if (!compact) ...[const _MonthPicker(), const SizedBox(width: 8)],
          const _NotificationsButton(),
          const SizedBox(width: 4),
          const _AccountMenu(),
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

/// Jumps to Timesheets for a chosen month (this month and the 11 before).
class _MonthPicker extends StatelessWidget {
  const _MonthPicker();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final months = [
      for (var i = 0; i < 12; i++) DateTime(now.year, now.month - i),
    ];
    return PopupMenuButton<DateTime>(
      tooltip: 'Open a month in Timesheets',
      position: PopupMenuPosition.under,
      onSelected: (month) => context.go(
        '/timesheets?month=${DateFormat('yyyy-MM').format(month)}',
      ),
      itemBuilder: (_) => [
        for (final month in months)
          PopupMenuItem(
            value: month,
            child: Text(DateFormat.yMMMM().format(month)),
          ),
      ],
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          border: Border.all(color: _border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.calendar_today_outlined, size: 15, color: _muted),
            const SizedBox(width: 8),
            Text(
              DateFormat.yMMM().format(now),
              style: const TextStyle(fontSize: 12, color: _ink),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.expand_more, size: 16, color: _muted),
          ],
        ),
      ),
    );
  }
}

class _NotificationsButton extends ConsumerWidget {
  const _NotificationsButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider);
    final attention = notifications
        .where((n) => n.level == NotificationLevel.attention)
        .length;
    return PopupMenuButton<AppNotification>(
      tooltip: 'Notifications',
      position: PopupMenuPosition.under,
      constraints: const BoxConstraints(minWidth: 300, maxWidth: 340),
      onSelected: (notification) => context.go(notification.route),
      itemBuilder: (_) => notifications.isEmpty
          ? [
              const PopupMenuItem(
                enabled: false,
                child: Text(
                  'You’re all caught up.',
                  style: TextStyle(fontSize: 12, color: _muted),
                ),
              ),
            ]
          : [
              for (final notification in notifications)
                PopupMenuItem(
                  value: notification,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color:
                                  notification.level ==
                                      NotificationLevel.attention
                                  ? _warning
                                  : _purple,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                notification.title,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                notification.detail,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: _muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
      child: SizedBox(
        width: 40,
        height: 40,
        child: Badge(
          isLabelVisible: notifications.isNotEmpty,
          label: Text('${notifications.length}'),
          backgroundColor: attention > 0 ? _warning : _purple,
          offset: const Offset(-4, 4),
          child: const Center(
            child: Icon(Icons.notifications_none, color: _muted),
          ),
        ),
      ),
    );
  }
}

class _AccountMenu extends ConsumerWidget {
  const _AccountMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identity = ref.watch(_identityProvider);
    return PopupMenuButton<String>(
      tooltip: 'Account',
      position: PopupMenuPosition.under,
      onSelected: (value) => switch (value) {
        'settings' => context.go('/settings'),
        'help' => _showHelp(context),
        _ => ref.read(authServiceProvider).signOut(),
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                identity.displayName,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              if (identity.email != null && identity.name != null)
                Text(
                  identity.email!,
                  style: const TextStyle(fontSize: 11, color: _muted),
                ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'settings', child: Text('Settings')),
        const PopupMenuItem(value: 'help', child: Text('Help & feedback')),
        const PopupMenuItem(value: 'sign-out', child: Text('Sign out')),
      ],
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _UserAvatar(),
            SizedBox(width: 2),
            Icon(Icons.expand_more, size: 16, color: _muted),
          ],
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo({this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: _purple,
      borderRadius: BorderRadius.all(Radius.circular(10)),
    ),
    child: SizedBox(
      width: size,
      height: size,
      child: Icon(Icons.schedule, color: Colors.white, size: size * 0.6),
    ),
  );
}

class _Sidebar extends ConsumerWidget {
  const _Sidebar({required this.selectedIndex});
  final int selectedIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identity = ref.watch(_identityProvider);
    final timerRunning = ref.watch(runningEntryProvider) != null;
    void go(String route) {
      // Close the drawer on phones before navigating.
      if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
        Navigator.of(context).pop();
      }
      context.go(route);
    }

    return Container(
      color: Colors.white,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(24, 22, 16, 20),
                    child: Row(
                      children: [
                        _Logo(),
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
                        Flexible(
                          child: Text(
                            'PERSONAL',
                            overflow: TextOverflow.fade,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: 9,
                              color: _subtle,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    child: Material(
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        side: const BorderSide(color: _border),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => go('/settings'),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0EEFF),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  identity.firstName.isEmpty
                                      ? '?'
                                      : identity.firstName[0].toUpperCase(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: _purple,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      identity.displayName,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: _ink,
                                      ),
                                    ),
                                    const Text(
                                      'Personal workspace',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: _subtle,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right,
                                size: 18,
                                color: _subtle,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const _SectionLabel('WORKSPACE'),
                  _NavItem(
                    icon: Icons.grid_view_rounded,
                    label: 'Dashboard',
                    selected: selectedIndex == 0,
                    onTap: () => go('/'),
                  ),
                  _NavItem(
                    icon: Icons.schedule_outlined,
                    label: 'Time tracking',
                    selected: selectedIndex == 1,
                    onTap: () => go('/time-tracking'),
                    activeDot: timerRunning,
                  ),
                  _NavItem(
                    icon: Icons.receipt_long_outlined,
                    label: 'Timesheets',
                    selected: selectedIndex == 2,
                    onTap: () => go('/timesheets'),
                  ),
                  _NavItem(
                    icon: Icons.work_outline,
                    label: 'Projects & assignments',
                    selected: selectedIndex == 3,
                    onTap: () => go('/projects'),
                  ),
                  _NavItem(
                    icon: Icons.people_outline,
                    label: 'Clients',
                    selected: selectedIndex == 4,
                    onTap: () => go('/clients'),
                  ),
                  const SizedBox(height: 24),
                  const _SectionLabel('INSIGHTS'),
                  _NavItem(
                    icon: Icons.calendar_month_outlined,
                    label: 'Leave & allowances',
                    selected: selectedIndex == 5,
                    onTap: () => go('/leave'),
                  ),
                  _NavItem(
                    icon: Icons.account_balance_wallet_outlined,
                    label: 'Budgets',
                    selected: selectedIndex == 9,
                    onTap: () => go('/budgets'),
                  ),
                  _NavItem(
                    icon: Icons.bolt_outlined,
                    label: 'Templates',
                    selected: selectedIndex == 6,
                    onTap: () => go('/templates'),
                  ),
                  _NavItem(
                    icon: Icons.show_chart,
                    label: 'Reports & analytics',
                    selected: selectedIndex == 7,
                    onTap: () => go('/reports'),
                  ),
                  const SizedBox(height: 24),
                  const _SectionLabel('PREFERENCES'),
                  _NavItem(
                    icon: Icons.tune,
                    label: 'Settings',
                    selected: selectedIndex == 8,
                    onTap: () => go('/settings'),
                  ),
                  const Spacer(),
                  const SizedBox(height: 16),
                  const _VacationBalanceCard(),
                  InkWell(
                    onTap: () => _showHelp(context),
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(20, 8, 20, 14),
                      child: Row(
                        children: [
                          Icon(Icons.help_outline, size: 18, color: _muted),
                          SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              'Help & feedback',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: _muted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 1, color: _border),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 6, 12),
                    child: Row(
                      children: [
                        const _UserAvatar(),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                identity.displayName,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _ink,
                                ),
                              ),
                              Text(
                                identity.email ?? 'Personal plan',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: _subtle,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'More',
                          icon: const Icon(
                            Icons.more_horiz,
                            size: 18,
                            color: _muted,
                          ),
                          onSelected: (value) => value == 'settings'
                              ? go('/settings')
                              : ref.read(authServiceProvider).signOut(),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'settings',
                              child: Text('Settings'),
                            ),
                            PopupMenuItem(
                              value: 'sign-out',
                              child: Text('Sign out'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VacationBalanceCard extends ConsumerWidget {
  const _VacationBalanceCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance = ref.watch(currentVacationBalanceProvider);
    String hours(double value) => NumberFormat.decimalPatternDigits(
      decimalDigits: 1,
    ).format(value).replaceFirst(RegExp(r'[.,]0$'), '');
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
                    const Expanded(
                      child: Text(
                        'Vacation balance',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF85899A),
                        ),
                      ),
                    ),
                    Text(
                      balance == null ? '— h' : '${hours(balance.remaining)}h',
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
                      : '${hours(balance.booked)}h of '
                            '${hours(balance.allowance)}h booked this year',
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
    this.activeDot = false,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;

  /// Green dot, e.g. while a timer runs.
  final bool activeDot;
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
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? const Color(0xFF594CE4)
                        : const Color(0xFF74798A),
                  ),
                ),
              ),
              if (activeDot)
                Tooltip(
                  message: 'Timer running',
                  child: Container(
                    width: 7,
                    height: 7,
                    margin: const EdgeInsets.only(right: 12),
                    decoration: const BoxDecoration(
                      color: Color(0xFF34A36B),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
