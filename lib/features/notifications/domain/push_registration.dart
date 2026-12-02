/// Whether this device gets Tempo's push notifications.
enum PushStatus {
  /// Not possible here (e.g. web without a push key, unsupported browser).
  unsupported,

  /// Allowed by the user, but this device isn't registered yet.
  notRegistered,

  /// Notifications are blocked in the browser or system settings.
  denied,

  /// Registered: reminders are pushed to this device.
  enabled,
}

/// Registers this device for push notifications (the end-of-day reminder
/// sent by the `sendReminders` function) in `users/{uid}/devices/{fid}`.
abstract interface class PushRegistration {
  Future<PushStatus> status();

  /// Asks for permission if needed (call from a user action: browsers only
  /// show the prompt then) and registers the device.
  Future<PushStatus> enable();

  /// Re-registers silently when permission was granted earlier, keeping the
  /// device record current. Never prompts.
  Future<void> refresh();

  /// Stops pushes to this device.
  Future<void> disable();

  /// App routes of notifications the user tapped (e.g. `/time-tracking`).
  Stream<String> get openedRoutes;
}
