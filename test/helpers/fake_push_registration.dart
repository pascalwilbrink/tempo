import 'package:tempo/features/notifications/domain/push_registration.dart';

/// Push registration that does nothing, for widget tests.
class FakePushRegistration implements PushRegistration {
  FakePushRegistration({this.current = PushStatus.notRegistered});

  PushStatus current;
  int refreshes = 0;
  int enables = 0;

  @override
  Future<PushStatus> status() async => current;

  @override
  Future<PushStatus> enable() async {
    enables++;
    return current = PushStatus.enabled;
  }

  @override
  Future<void> refresh() async => refreshes++;

  @override
  Future<void> disable() async => current = PushStatus.notRegistered;

  @override
  Stream<String> get openedRoutes => const Stream.empty();
}
