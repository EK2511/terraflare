import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:web/web.dart' as web;

/// Real browser permission prompts. Returns granted, denied or unsupported.
///
/// The callbacks are declared over [JSAny] and read with js_interop_unsafe on
/// purpose: a typed cast inside a JS callback throws silently (the browser
/// swallows it), which used to leave the future pending until the timeout and
/// made the header sit on "locating" forever.
Future<String> requestLocationPermission() {
  final done = Completer<String>();
  void finish(String v) {
    if (!done.isCompleted) done.complete(v);
  }
  try {
    web.window.navigator.geolocation.getCurrentPosition(
      ((JSAny? p) => finish('granted')).toJS,
      ((JSAny? e) {
        var code = 1;
        try {
          final v = (e as JSObject)['code'];
          if (v != null) code = (v as JSNumber).toDartInt;
        } catch (_) {}
        finish(code == 1 ? 'denied' : 'unsupported');
      }).toJS,
      web.PositionOptions(enableHighAccuracy: true, timeout: 12000, maximumAge: 60000),
    );
  } catch (_) {
    finish('unsupported');
  }
  return done.future.timeout(const Duration(seconds: 14), onTimeout: () => 'denied');
}

Future<String> requestNotificationPermission() async {
  try {
    final r = await web.Notification.requestPermission().toDart.timeout(const Duration(seconds: 25), onTimeout: () => 'denied'.toJS);
    final v = r.toDart;
    return v == 'granted' ? 'granted' : 'denied';
  } catch (_) {
    return 'unsupported';
  }
}

/// Current browser position as [lat, lon], or null when denied or unavailable.
Future<List<double>?> currentPosition() {
  final done = Completer<List<double>?>();
  void finish(List<double>? v) {
    if (!done.isCompleted) done.complete(v);
  }
  try {
    web.window.navigator.geolocation.getCurrentPosition(
      ((JSAny? p) {
        try {
          final coords = (p as JSObject)['coords'] as JSObject;
          final lat = ((coords['latitude'] as JSNumber)).toDartDouble;
          final lon = ((coords['longitude'] as JSNumber)).toDartDouble;
          finish([lat, lon]);
        } catch (_) {
          finish(null);
        }
      }).toJS,
      ((JSAny? e) => finish(null)).toJS,
      web.PositionOptions(enableHighAccuracy: true, timeout: 10000, maximumAge: 60000),
    );
  } catch (_) {
    finish(null);
  }
  return done.future.timeout(const Duration(seconds: 8), onTimeout: () => null);
}
