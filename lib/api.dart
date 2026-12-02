import 'dart:async';
import 'dart:convert';
import 'socket_errors.dart' if (dart.library.io) 'socket_errors_io.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiError implements Exception {
  final String message;
  final int code;
  final Map<String, dynamic>? data;
  ApiError(this.message, this.code, [this.data]);
  @override
  String toString() => message;
}

class Api {
  static const configuredBase = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8080',
  );
  static String get base {
    if (const bool.hasEnvironment('API_BASE_URL')) {
      return configuredBase.replaceAll(RegExp(r'/+$'), '');
    }
    if (kIsWeb) return Uri.base.origin;
    return defaultTargetPlatform == TargetPlatform.android
        ? configuredBase
        : 'http://localhost:8080';
  }

  static bool sessionEnded = false;
  static String? token;
  static Future<void> Function()? onSession;
  static Map<String, dynamic>? user;
  static http.Client client = http.Client();
  static const requestTimeout = Duration(seconds: 15);
  static const _sessionKey = 'terraflare.session.v1';

  static Future<void> persistSession() async {
    final prefs = await SharedPreferences.getInstance();
    if (token == null || user == null) {
      await prefs.remove(_sessionKey);
    } else {
      await prefs.setString(
        _sessionKey,
        jsonEncode({'token': token, 'user': user}),
      );
    }
  }

  static Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sessionKey);
    if (raw == null) return;
    try {
      final data = jsonDecode(raw);
      if (data is! Map || data['token'] is! String || data['user'] is! Map) {
        throw const FormatException();
      }
      token = data['token'] as String;
      user = Map<String, dynamic>.from(data['user'] as Map);
    } on FormatException {
      token = null;
      user = null;
      await prefs.remove(_sessionKey);
    }
  }

  static Future<void> validateRestoredSession() async {
    if (token == null) return;
    try {
      final data = await call('GET', '/me');
      if (data['user'] is Map<String, dynamic>) {
        user = Map<String, dynamic>.from(data['user']);
        await persistSession();
      }
    } on ApiError catch (e) {
      if (e.code == 401 || e.code == 403) {
        sessionEnded = true;
        token = null;
        user = null;
        await persistSession();
      }
      // Keep the saved session when offline; do not log users out on a timeout.
    }
  }

  static Future<Map<String, dynamic>> call(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    try {
      final request = http.Request(method, Uri.parse('$base/api$path'));
      request.headers.addAll({
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      });
      if (body != null && method != 'GET') request.body = jsonEncode(body);
      if (!{'GET', 'POST', 'PUT', 'DELETE', 'PATCH'}.contains(method)) {
        throw ApiError('نوع الطلب غير مدعوم', 0);
      }
      final response = await (() async => http.Response.fromStream(
        await client.send(request),
      ))().timeout(requestTimeout);
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      if (response.statusCode >= 400) {
        throw ApiError(
          (decoded['error'] ?? 'حصلت مشكلة في الطلب').toString(),
          response.statusCode,
          decoded,
        );
      }
      return decoded;
    } on TimeoutException {
      throw ApiError('السيرفر اتأخر في الرد. حاول تاني.', 0);
    } on http.ClientException {
      // IOClient wraps SocketException; BrowserClient uses the same exception on web.
      throw ApiError('تعذر الاتصال بالسيرفر. راجع الإنترنت وعنوان السيرفر.', 0);
    } on FormatException {
      throw ApiError('رد السيرفر غير صالح. حاول تاني أو تواصل مع الدعم.', 0);
    } catch (e) {
      if (isSocketError(e)) {
        throw ApiError(
          'تعذر الاتصال بالسيرفر. راجع الإنترنت وعنوان السيرفر.',
          0,
        );
      }
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> login(
    String identifier,
    String password,
  ) async {
    final data = await call('POST', '/auth/login', {
      'identifier': identifier,
      'password': password,
    });
    if (data['twoFactor'] == true) return data;
    return acceptSession(data);
  }

  /// Store a token + user returned by the 2FA verify call.
  static Future<Map<String, dynamic>> acceptSession(Map<String, dynamic> data) async {
    if (data['token'] is! String || data['user'] is! Map<String, dynamic>) {
      throw ApiError('رد تسجيل الدخول غير صالح', 0);
    }
    token = data['token'] as String;
    user = Map<String, dynamic>.from(data['user']);
    await persistSession();
    final cb = onSession;
    if (cb != null) cb().catchError((_) {});
    return user!;
  }

  static Future<Map<String, dynamic>> register(Map<String, dynamic> form) =>
      call('POST', '/auth/register', form);
  static Future<void> logout() async {
    final oldToken = token;
    token = null;
    user = null;
    await persistSession();
    if (oldToken != null) {
      try {
        final request = http.Request(
          'POST',
          Uri.parse('$base/api/auth/logout'),
        );
        request.headers['Authorization'] = 'Bearer $oldToken';
        await (() async => http.Response.fromStream(
          await client.send(request),
        ))().timeout(requestTimeout);
      } catch (_) {
        /* Local logout must work offline too. */
      }
    }
  }
}
