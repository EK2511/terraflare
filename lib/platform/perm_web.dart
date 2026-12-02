import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

/// Real browser permission prompts. Returns granted, denied or unsupported.
Future<String> requestLocationPermission() {
  final done = Completer<String>();
  try {
    web.window.navigator.geolocation.getCurrentPosition(
      ((web.GeolocationPosition p) {
        if (!done.isCompleted) done.complete('granted');
      }).toJS,
      ((web.GeolocationPositionError e) {
        if (!done.isCompleted) done.complete(e.code == 1 ? 'denied' : 'unsupported');
      }).toJS,
    );
  } catch (_) {
    done.complete('unsupported');
  }
  return done.future.timeout(const Duration(seconds: 40), onTimeout: () => 'denied');
}

Future<String> requestNotificationPermission() async {
  try {
    final r = (await web.Notification.requestPermission().toDart).toDart;
    return r == 'granted' ? 'granted' : (r == 'denied' ? 'denied' : 'denied');
  } catch (_) {
    return 'unsupported';
  }
}

/// Current browser position as [lat, lon], or null when denied or unavailable.
Future<List<double>?> currentPosition() {
  final done = Completer<List<double>?>();
  try {
    web.window.navigator.geolocation.getCurrentPosition(
      ((web.GeolocationPosition p) {
        if (!done.isCompleted) done.complete([p.coords.latitude, p.coords.longitude]);
      }).toJS,
      ((web.GeolocationPositionError e) {
        if (!done.isCompleted) done.complete(null);
      }).toJS,
    );
  } catch (_) {
    done.complete(null);
  }
  return done.future.timeout(const Duration(seconds: 20), onTimeout: () => null);
}
