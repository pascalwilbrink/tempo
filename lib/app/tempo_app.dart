import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'router.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/tempo_palette.dart';
import '../features/settings/application/settings_providers.dart';
import '../features/settings/domain/user_settings.dart';

class TempoApp extends ConsumerWidget {
  const TempoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final use24HourClock = ref.watch(settingsProvider).use24HourClock;
    final preference = ref.watch(settingsProvider.select((s) => s.theme));
    final dark = switch (preference) {
      ThemePreference.light => false,
      ThemePreference.dark => true,
      ThemePreference.system =>
        MediaQuery.platformBrightnessOf(context) == Brightness.dark,
    };
    // Pages read their colors through `themed` while building; a new key
    // rebuilds everything when the theme changes.
    TempoPalette.isDark = dark;
    return MaterialApp.router(
      key: ValueKey(dark),
      title: 'Tempo',
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.dark : AppTheme.light,
      routerConfig: appRouter,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(alwaysUse24HourFormat: use24HourClock),
        child: child!,
      ),
    );
  }
}
