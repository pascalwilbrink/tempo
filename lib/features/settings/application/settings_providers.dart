import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/firebase_auth_service.dart';
import '../../clients/application/client_providers.dart';
import '../data/firestore_settings_repository.dart';
import '../domain/settings_repository.dart';
import '../domain/user_settings.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return FirestoreSettingsRepository(
    firestore: ref.watch(firebaseFirestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
  );
});

final settingsStreamProvider = StreamProvider<UserSettings>((ref) {
  // Re-subscribe when the signed-in user changes.
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return Stream.value(const UserSettings());
  return ref.watch(settingsRepositoryProvider).watchSettings();
});

/// Current settings, falling back to defaults while loading.
final settingsProvider = Provider<UserSettings>((ref) {
  return ref.watch(settingsStreamProvider).valueOrNull ?? const UserSettings();
});

/// Ticks once a minute so time-based UI (like the reminder) stays current.
final minuteClockProvider = StreamProvider<DateTime>((ref) async* {
  yield DateTime.now();
  yield* Stream.periodic(const Duration(minutes: 1), (_) => DateTime.now());
});
