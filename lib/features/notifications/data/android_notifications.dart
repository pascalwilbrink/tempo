import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../../firebase_options.dart';
import '../../templates/application/default_hours_service.dart';
import '../../templates/data/firestore_template_repository.dart';
import '../../time_tracking/data/firestore_time_entry_repository.dart';
import '../../work/data/firestore_work_repository.dart';

/// Android notifications for Tempo's reminders.
///
/// On Android, `sendReminders` sends *data* messages (no notification
/// payload), so the app builds the notification itself: the logo as small
/// (silhouette) and large icon, and action buttons ("Open Tempo", and on the
/// "log today's hours" reminder "Default hours", which logs the weekday's
/// default template without opening the app). Web keeps the notifications
/// FCM shows by itself.
///
/// Data keys: `title`, `body`, `route` (opened on tap), `kind` (`daily` /
/// `expense`, one notification each) and `defaultHours` (`'true'` adds the
/// button).
abstract final class AndroidNotifications {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static final _opened = StreamController<String>.broadcast();
  static String? _launchRoute;

  static const _channel = AndroidNotificationChannel(
    'reminders',
    'Reminders',
    description: 'End-of-day and expense reminders',
    importance: Importance.high,
  );

  static const openAction = 'open';
  static const defaultHoursAction = 'default_hours';

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Routes of notifications the user tapped (or opened with "Open
  /// Tempo"), starting with the one that launched the app, if any.
  static Stream<String> get openedRoutes async* {
    final launch = _launchRoute;
    _launchRoute = null;
    if (launch != null) yield launch;
    yield* _opened.stream;
  }

  /// Sets up notifications and message handling. Call in `main` after
  /// `Firebase.initializeApp`, before `runApp`.
  static Future<void> initialize() async {
    if (!supported) return;
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    await _initializePlugin(
      onResponse: _onForegroundResponse,
      onBackgroundResponse: notificationActionBackgroundHandler,
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final response = launch?.notificationResponse;
    if ((launch?.didNotificationLaunchApp ?? false) && response != null) {
      _launchRoute = _routeOf(response.payload);
    }
    // While the app is open, data messages arrive here; show them too.
    FirebaseMessaging.onMessage.listen((message) => show(message.data));
  }

  static Future<void> _initializePlugin({
    DidReceiveNotificationResponseCallback? onResponse,
    DidReceiveBackgroundNotificationResponseCallback? onBackgroundResponse,
  }) async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_tempo'),
      ),
      onDidReceiveNotificationResponse: onResponse,
      onDidReceiveBackgroundNotificationResponse: onBackgroundResponse,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);
  }

  static int _idOf(String? kind) => kind == 'expense' ? 2 : 1;

  /// `route|kind` (the payload carries both).
  static String? _routeOf(String? payload) {
    final route = payload?.split('|').first;
    return route == null || route.isEmpty ? null : route;
  }

  static String? _kindOf(String? payload) {
    final parts = payload?.split('|');
    return parts != null && parts.length > 1 ? parts[1] : null;
  }

  static AndroidNotificationDetails _details({
    List<AndroidNotificationAction> actions = const [],
  }) => AndroidNotificationDetails(
    _channel.id,
    _channel.name,
    channelDescription: _channel.description,
    importance: Importance.high,
    priority: Priority.high,
    icon: 'ic_stat_tempo',
    color: const Color(0xFF0057F7),
    largeIcon: const DrawableResourceAndroidBitmap('ic_notification_large'),
    actions: actions,
  );

  /// Shows the notification for a reminder's data message.
  static Future<void> show(Map<String, dynamic> data) async {
    final title = data['title'] as String?;
    if (!supported || title == null) return;
    final kind = data['kind'] as String?;
    final route = data['route'] as String? ?? '/';
    await _plugin.show(
      id: _idOf(kind),
      title: title,
      body: data['body'] as String?,
      payload: '$route|${kind ?? ''}',
      notificationDetails: NotificationDetails(
        android: _details(
          actions: [
            const AndroidNotificationAction(
              openAction,
              'Open Tempo',
              showsUserInterface: true,
            ),
            if (data['defaultHours'] == 'true')
              const AndroidNotificationAction(
                defaultHoursAction,
                'Default hours',
                cancelNotification: false,
              ),
          ],
        ),
      ),
    );
  }

  static void _onForegroundResponse(NotificationResponse response) {
    if (response.actionId == defaultHoursAction) {
      unawaited(logDefaultHours(response.payload));
      return;
    }
    final route = _routeOf(response.payload);
    if (route != null) _opened.add(route);
  }

  /// Runs "Default hours" and replaces the notification with the outcome.
  /// Works in a background isolate too (Firebase must be initialized).
  static Future<void> logDefaultHours(String? payload) async {
    String message;
    try {
      final auth = FirebaseAuth.instance;
      // The saved sign-in is restored asynchronously in a fresh isolate.
      final user = auth.currentUser ?? await auth.authStateChanges().first;
      if (user == null) {
        message = 'Open Tempo and sign in first.';
      } else {
        final firestore = FirebaseFirestore.instance;
        message = await DefaultHoursService(
          templates: FirestoreTemplateRepository(
            firestore: firestore,
            auth: auth,
          ),
          work: FirestoreWorkRepository(firestore: firestore, auth: auth),
          timeEntries: FirestoreTimeEntryRepository(
            firestore: firestore,
            auth: auth,
          ),
        ).logToday(DateTime.now());
      }
    } catch (error) {
      message = 'Could not log your hours: $error';
    }
    await _plugin.show(
      id: _idOf(_kindOf(payload)),
      title: 'Tempo',
      body: message,
      payload: payload,
      notificationDetails: NotificationDetails(
        android: _details(
          actions: const [
            AndroidNotificationAction(
              openAction,
              'Open Tempo',
              showsUserInterface: true,
            ),
          ],
        ),
      ),
    );
  }
}

/// Data messages while the app is in the background or closed (its own
/// isolate).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Same background callback as the app registers, so it isn't replaced.
  await AndroidNotifications._initializePlugin(
    onBackgroundResponse: notificationActionBackgroundHandler,
  );
  await AndroidNotifications.show(message.data);
}

/// Notification buttons that don't open the app ("Default hours"), while
/// it isn't running (its own isolate).
@pragma('vm:entry-point')
Future<void> notificationActionBackgroundHandler(
  NotificationResponse response,
) async {
  if (response.actionId != AndroidNotifications.defaultHoursAction) return;
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Same background callback as the app registers, so it isn't replaced.
  await AndroidNotifications._initializePlugin(
    onBackgroundResponse: notificationActionBackgroundHandler,
  );
  await AndroidNotifications.logDefaultHours(response.payload);
}
