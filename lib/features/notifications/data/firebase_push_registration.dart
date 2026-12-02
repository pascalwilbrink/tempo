import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_installations/firebase_app_installations.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../domain/push_registration.dart';
import 'android_notifications.dart';

/// Web push key (Firebase console → Project settings → Cloud Messaging →
/// Web Push certificates). Public; passed at build time with
/// `--dart-define=FCM_VAPID_KEY=...`. Without it, web push is unavailable.
const fcmVapidKey = String.fromEnvironment('FCM_VAPID_KEY');

/// Service worker that shows pushes while the web app is closed. Relative,
/// so it resolves under the app's base href (`/tempo/`).
const _webServiceWorker = 'firebase-messaging-sw.js';

class FirebasePushRegistration implements PushRegistration {
  FirebasePushRegistration({
    required FirebaseMessaging messaging,
    required FirebaseInstallations installations,
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
  }) : _messaging = messaging,
       _installations = installations,
       _firestore = firestore,
       _auth = auth {
    _messaging.onRegistered.listen(_save);
    _messaging.onUnregistered.listen(_remove);
  }

  final FirebaseMessaging _messaging;

  /// FCM addresses devices by their Firebase Installation ID (FID).
  final FirebaseInstallations _installations;
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> get _devices {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('A signed-in user is required to register devices.');
    }
    return _firestore.collection('users').doc(user.uid).collection('devices');
  }

  String? _fid;

  Future<void> _save(String fid) async {
    _fid = fid;
    if (_auth.currentUser == null) return;
    final now = Timestamp.fromDate(DateTime.now());
    await _devices.doc(fid).set({
      'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
      'createdAt': now,
      'updatedAt': now,
    }, SetOptions(merge: true));
  }

  Future<void> _remove(String fid) async {
    if (_fid == fid) _fid = null;
    if (_auth.currentUser == null) return;
    await _devices.doc(fid).delete();
  }

  Future<bool> _supported() async =>
      (!kIsWeb || fcmVapidKey.isNotEmpty) && await _messaging.isSupported();

  Future<void> _register() async {
    await _messaging.register(
      vapidKey: kIsWeb ? fcmVapidKey : null,
      serviceWorkerScriptPath: kIsWeb ? _webServiceWorker : null,
    );
    // onRegistered also reports it, but not necessarily again for a device
    // that was registered before; read it directly so it is saved now.
    await _save(await _installations.getId());
  }

  static PushStatus _fromSettings(NotificationSettings settings) =>
      switch (settings.authorizationStatus) {
        AuthorizationStatus.denied ||
        AuthorizationStatus.deniedPermanently => PushStatus.denied,
        AuthorizationStatus.authorized ||
        AuthorizationStatus.provisional => PushStatus.notRegistered,
        AuthorizationStatus.notDetermined => PushStatus.notRegistered,
      };

  @override
  Future<PushStatus> status() async {
    if (!await _supported()) return PushStatus.unsupported;
    final status = _fromSettings(await _messaging.getNotificationSettings());
    if (status != PushStatus.notRegistered || _fid == null) return status;
    final device = await _devices.doc(_fid).get();
    return device.exists ? PushStatus.enabled : PushStatus.notRegistered;
  }

  @override
  Future<PushStatus> enable() async {
    if (!await _supported()) return PushStatus.unsupported;
    final settings = await _messaging.requestPermission();
    final status = _fromSettings(settings);
    if (status == PushStatus.denied ||
        settings.authorizationStatus == AuthorizationStatus.notDetermined) {
      return status;
    }
    await _register();
    return PushStatus.enabled;
  }

  @override
  Future<void> refresh() async {
    if (!await _supported()) return;
    final settings = await _messaging.getNotificationSettings();
    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      await _register();
    }
  }

  @override
  Future<void> disable() async {
    final fid = _fid;
    await _messaging.unregister();
    if (fid != null) await _remove(fid);
  }

  @override
  Stream<String> get openedRoutes {
    // FCM-shown notifications (web), and on Android the ones Tempo shows
    // itself (`AndroidNotifications`).
    final controller = StreamController<String>();
    final subscriptions = <StreamSubscription<String>>[];
    controller.onListen = () async {
      final initial = await _messaging.getInitialMessage();
      final route = initial?.data['route'];
      if (route is String) controller.add(route);
      subscriptions
        ..add(
          FirebaseMessaging.onMessageOpenedApp
              .map((message) => message.data['route'])
              .where((route) => route is String)
              .cast<String>()
              .listen(controller.add),
        )
        ..add(AndroidNotifications.openedRoutes.listen(controller.add));
    };
    controller.onCancel = () async {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
    };
    return controller.stream;
  }
}
