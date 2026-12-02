import 'user_settings.dart';

abstract interface class SettingsRepository {
  /// Emits the stored settings, or defaults when none are stored yet.
  Stream<UserSettings> watchSettings();

  Future<void> saveSettings(UserSettings settings);
}
