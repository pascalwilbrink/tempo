import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/data/firebase_auth_service.dart';
import '../features/auth/presentation/sign_in_page.dart';
import '../features/auth/presentation/unauthorized_page.dart';
import '../features/dashboard/presentation/dashboard_page.dart';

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
    GoRoute(path: '/', builder: (context, state) => const DashboardPage()),
    GoRoute(path: '/sign-in', builder: (context, state) => const SignInPage()),
    GoRoute(
      path: '/unauthorized',
      builder: (context, state) => const UnauthorizedPage(),
    ),
  ],
);
