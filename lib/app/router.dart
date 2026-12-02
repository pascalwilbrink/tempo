import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/data/firebase_auth_service.dart';
import '../features/auth/presentation/sign_in_page.dart';
import '../features/auth/presentation/unauthorized_page.dart';
import '../features/clients/presentation/clients_page.dart';
import '../features/dashboard/presentation/dashboard_page.dart';
import '../features/leave/presentation/leave_page.dart';
import '../features/reports/presentation/reports_page.dart';
import '../features/settings/presentation/settings_page.dart';
import '../features/time_tracking/presentation/time_tracking_page.dart';
import '../features/timesheets/presentation/timesheets_page.dart';
import '../features/templates/presentation/templates_page.dart';
import '../features/work/presentation/projects_page.dart';
import '../features/work/presentation/work_overview_page.dart';
import '../features/budgets/presentation/budgets_page.dart';
import 'app_shell.dart';

class AuthRefreshNotifier extends ChangeNotifier {
  AuthRefreshNotifier() {
    _subscription = FirebaseAuth.instance.authStateChanges().listen(
      (_) => notifyListeners(),
    );
  }

  late final StreamSubscription<User?> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

final _authRefreshNotifier = AuthRefreshNotifier();

final GoRouter appRouter = GoRouter(
  initialLocation: '/',
  refreshListenable: _authRefreshNotifier,
  redirect: (context, state) {
    final user = FirebaseAuth.instance.currentUser;
    final location = state.matchedLocation;

    final authorized =
        user != null &&
        user.email?.toLowerCase() == allowedEmail &&
        user.emailVerified;

    if (authorized) {
      return location == '/sign-in' || location == '/unauthorized' ? '/' : null;
    }

    if (user != null) {
      return location == '/unauthorized' ? null : '/unauthorized';
    }

    return location == '/sign-in' ? null : '/sign-in';
  },
  routes: [
    GoRoute(path: '/sign-in', builder: (context, state) => const SignInPage()),
    GoRoute(
      path: '/unauthorized',
      builder: (context, state) => const UnauthorizedPage(),
    ),
    ShellRoute(
      builder: (context, state, child) => AppShell(child: child),
      routes: [
        GoRoute(path: '/', builder: (context, state) => const DashboardPage()),
        GoRoute(
          path: '/time-tracking',
          builder: (context, state) => const TimeTrackingPage(),
        ),
        GoRoute(
          path: '/templates',
          builder: (context, state) => const TemplatesPage(),
        ),
        GoRoute(
          path: '/clients',
          builder: (context, state) => const ClientsPage(),
        ),
        GoRoute(
          path: '/timesheets',
          builder: (context, state) {
            // `?month=2026-11` opens that month (used by the month picker).
            final month = DateTime.tryParse(
              '${state.uri.queryParameters['month'] ?? ''}-01',
            );
            return TimesheetsPage(
              key: ValueKey(state.uri.queryParameters['month']),
              initialMonth: month,
            );
          },
        ),
        GoRoute(
          path: '/reports',
          builder: (context, state) => const ReportsPage(),
        ),
        GoRoute(
          path: '/settings',
          builder: (context, state) => const SettingsPage(),
        ),
        GoRoute(path: '/leave', builder: (context, state) => const LeavePage()),
        GoRoute(
          path: '/budgets',
          builder: (context, state) => const BudgetsPage(),
        ),
        GoRoute(
          path: '/projects',
          builder: (context, state) => const WorkOverviewPage(),
        ),
        GoRoute(
          path: '/projects/manage',
          builder: (context, state) => const ProjectsPage(),
        ),
        GoRoute(
          path: '/assignments',
          redirect: (context, state) => '/projects',
        ),
      ],
    ),
  ],
);
