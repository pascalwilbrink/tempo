import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/notification_providers.dart';

/// Keeps this device's push registration current (silently, only if
/// notifications were allowed before) and opens the page of a tapped
/// notification. Lives in the app shell, so only while signed in.
class PushListener extends ConsumerStatefulWidget {
  const PushListener({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<PushListener> createState() => _PushListenerState();
}

class _PushListenerState extends ConsumerState<PushListener> {
  StreamSubscription<String>? _opened;

  @override
  void initState() {
    super.initState();
    final push = ref.read(pushRegistrationProvider);
    unawaited(
      push.refresh().then(
        (_) => ref.invalidate(pushStatusProvider),
        onError: (Object error) =>
            debugPrint('Push registration failed: $error'),
      ),
    );
    _opened = push.openedRoutes.listen((route) {
      if (mounted && route.startsWith('/')) context.go(route);
    }, onError: (Object error) => debugPrint('Push open failed: $error'));
  }

  @override
  void dispose() {
    _opened?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
