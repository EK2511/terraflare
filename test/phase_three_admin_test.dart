import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terraflare/api.dart';
import 'package:terraflare/admin_health.dart';
import 'package:terraflare/admin_maint.dart';
import 'package:terraflare/admin_settings.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
Map<String, dynamic> _health() => {
  'uptimeSec': 60, 'incidents': 2, 'open': 1, 'errorsHour': 3, 'availability': 99.5, 'auditCount': 4, 'dbBytes': 2048, 'sessions': 2,
  'latency': {'count': 2, 'avgMs': 12, 'buckets': [{'t': 'a', 'ms': 10}, {'t': 'b', 'ms': 14}]},
  'components': [
    {'key': 'core', 'name': 'TerraFlare Core', 'status': 'slow', 'detail': 'بطيء'},
    {'key': 'db', 'name': 'قاعدة البيانات', 'status': 'ok', 'detail': 'متصل'},
    {'key': 'ai', 'name': 'AI Component', 'status': 'unavailable', 'detail': 'غير موصول'},
  ],
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Api.token = 't';
    Api.user = {'id': 'self', 'role': 'admin', 'name': 'م'};
  });
  tearDown(() {
    Api.client.close();
    Api.client = http.Client();
  });
  Widget host(Widget w) => MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: w));

  testWidgets('health shows real states and an unconnected service has no fake restart', (tester) async {
    final posts = <String>[];
    Api.client = MockClient((r) async {
      if (r.method != 'GET') posts.add(r.url.path);
      return http.Response(jsonEncode(_health()), 200, headers: _json);
    });
    await tester.pumpWidget(host(const SystemHealthPage()));
    await tester.pumpAndSettle();
    expect(find.text('بطيء'), findsWidgets);
    expect(find.text('99.5%'), findsOneWidget);
    expect(find.text('مرحلة أو أكثر غير متصلة'), findsOneWidget);
    await tester.tap(find.text('خط البيانات'));
    await tester.pumpAndSettle();
    expect(find.textContaining('إعادة تشغيل'), findsNothing);
    expect(find.text('غير موصول'), findsWidgets);
    expect(find.textContaining('حالة كل مرحلة'), findsNothing, reason: 'no screen-explaining caption');
    expect(posts, isEmpty);
  });

  testWidgets('settings hub opens thresholds, rejects bad value and saves a good one', (tester) async {
    final saved = <Map>[];
    var fail = true;
    Api.client = MockClient((r) async {
      if (r.method == 'PUT') {
        final b = jsonDecode(r.body) as Map;
        if (fail) return http.Response(jsonEncode({'error': 'حد الخطورة يجب أن يكون بين 1 و100'}), 400, headers: _json);
        saved.add(b);
        return http.Response(jsonEncode({'settings': b}), 200, headers: _json);
      }
      return http.Response(jsonEncode({'settings': {'alertRadiusKm': 5, 'confidenceHigh': 80, 'confidenceMedium': 50, 'confidenceLow': 30, 'riskThreshold': 82, 'autoAlert': true, 'manualApproval': false}}), 200, headers: _json);
    });
    await tester.pumpWidget(host(SettingsHub(maintenance: () => const MaintenancePage())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('عتبات التنبيه والخطر'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('لم يتم الحفظ'), findsOneWidget);
    await tester.tap(find.text('تصحيح القيم'));
    await tester.pumpAndSettle();
    fail = false;
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('تم حفظ الإعدادات'), findsOneWidget);
    expect(saved.single['riskThreshold'], 82);
  });
}
