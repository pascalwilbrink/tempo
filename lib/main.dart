import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/tempo_app.dart';
import 'features/notifications/data/android_notifications.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await _activateAppCheck();
  await AndroidNotifications.initialize();

  runApp(const ProviderScope(child: TempoApp()));
}

/// reCAPTCHA Enterprise site key for App Check on web (public; passed with
/// `--dart-define=RECAPTCHA_SITE_KEY=...`, see deploy-web.yml).
const _recaptchaSiteKey = String.fromEnvironment('RECAPTCHA_SITE_KEY');

/// App Check proves requests come from this app. `generateTimesheet`
/// requires it. Web only: Android's provider (Play Integrity) only accepts
/// apps installed from Google Play, and Tempo's APK comes from GitHub
/// Releases, so generating is a web feature (`timesheetGenerationAvailable`).
Future<void> _activateAppCheck() async {
  if (!kIsWeb) return;
  if (kDebugMode) {
    // Prints a debug token in the browser console; register it in the
    // Firebase console (App Check > Apps > Manage debug tokens).
    await FirebaseAppCheck.instance.activate(providerWeb: WebDebugProvider());
  } else if (_recaptchaSiteKey.isNotEmpty) {
    await FirebaseAppCheck.instance.activate(
      providerWeb: ReCaptchaEnterpriseProvider(_recaptchaSiteKey),
    );
  }
}
