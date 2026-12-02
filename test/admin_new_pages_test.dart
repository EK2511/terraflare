import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terraflare/api.dart';
import 'package:terraflare/admin_accounts.dart';
import 'package:terraflare/admin_regions.dart';
import 'package:terraflare/admin_settings.dart';
import 'package:terraflare/admin_health.dart';

Map<String, dynamic> body(String path) {
  if (path.endsWith('/admin/regions')) {
    return {'regions': [{'id': 'RG1', 'name': 'المعادي', 'areas': 0, 'geojson': {'type': 'Polygon', 'coordinates': [[[31.2, 30.0], [31.3, 30.0], [31.3, 30.1], [31.2, 30.0]]]}}]};
  }
  if (path.endsWith('/admin/settings')) {
    return {'settings': {'riskThreshold': 82, 'alertRadiusKm': 5, 'confidenceLow': 30, 'confidenceMedium': 50, 'confidenceHigh': 80, 'autoAlert': true, 'manualApproval': false}};
  }
  if (path.endsWith('/admin/health')) return {'latency': {'avgMs': 3, 'buckets': []}, 'sessions': 1, 'dbBytes': 2048};
  return {'ok': true};
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Api.token = 'token';
    Api.user = {'id': 'self', 'role': 'admin', 'name': 'المسؤول'};
    Api.client = MockClient((r) async => http.Response(jsonEncode(body(r.url.path)), 200, headers: {'content-type': 'application/json; charset=utf-8'}));
  });
  tearDown(() {
    Api.client.close();
    Api.client = http.Client();
  });
  for (final size in [const Size(360, 800), const Size(390, 844), const Size(800, 1280)]) {
    testWidgets('new admin pages have no overflow at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final user = {'id': 'u1', 'role': 'officer', 'name': 'ضابط', 'perms': {'reviewReports': true, 'confirmIncidents': false, 'manageDispatch': true}};
      final pages = <Widget>[
        PermissionsPage(user),
        const RegionsPage(),
        RegionEdit(region: (body('/admin/regions')['regions'] as List).first as Map<String, dynamic>),
        const RegionEdit(),
        const SatelliteSettingsPage(),
        const ComponentPage({'name': 'TerraFlare Core', 'status': 'ok', 'detail': 'يعمل'}),
      ];
      for (final p in pages) {
        await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: p)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: p.runtimeType.toString());
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }
  testWidgets('permissions page saves the three real switches and shows the result', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? sent;
    Api.client = MockClient((r) async {
      if (r.method == 'PUT') sent = r.body;
      return http.Response(jsonEncode({'user': {'id': 'u1', 'role': 'officer', 'name': 'ضابط'}}), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });
    await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: PermissionsPage({'id': 'u1', 'role': 'officer', 'name': 'ضابط'}))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد الحوادث'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('تم تحديث الحساب'), findsOneWidget);
    expect(jsonDecode(sent!)['confirmIncidents'], false);
    expect(jsonDecode(sent!).containsKey('systemSettings'), false);
  });
}
