// Firebase Cloud Messaging wiring. Android only for now: the native config comes
// from android/app/google-services.json, and the web build skips push entirely
// (web push needs a separate VAPID certificate).
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'api.dart';

class Push {
  static bool _started = false;

  static Future<void> init() async {
    if (kIsWeb || _started) return;
    _started = true;
    try {
      await Firebase.initializeApp();
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission();
      fm.onTokenRefresh.listen((t) {
        if (Api.token != null) {
          Api.call('POST', '/me/push-token', {'token': t, 'platform': 'android'}).catchError((_) => <String, dynamic>{});
        }
      });
    } catch (_) {
      // Firebase not configured on this build; push stays unavailable.
    }
  }

  /// Register the current device's token for the logged-in user.
  static Future<void> register() async {
    if (kIsWeb) return;
    try {
      final t = await FirebaseMessaging.instance.getToken();
      if (t != null && Api.token != null) {
        await Api.call('POST', '/me/push-token', {'token': t, 'platform': 'android'});
      }
    } catch (_) {}
  }
}
